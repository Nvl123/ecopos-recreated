import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:drift/drift.dart' show BooleanExpressionOperators, StringExpressionOperators, Value;
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:image_picker/image_picker.dart';

import '../cloud/cloud_auth_api.dart';
import '../cloud/cloud_auth_controller.dart';
import '../cloud/cloud_media_api.dart';
import '../local/app_database.dart';
import '../repositories/repositories.dart';
import 'media_cache_store.dart';

enum MediaPurpose { product, logo }

enum MediaImageSource { camera, gallery }

class MediaException implements Exception {
  const MediaException(this.message);

  final String message;

  @override
  String toString() => 'MediaException: $message';
}

/// Dimension and payload constraints matching the UI spec & backend R2 limits.
class MediaImageSpec {
  const MediaImageSpec._();

  static const int productMaxWidth = 800;
  static const int productMaxHeight = 800;
  static const int productMaxBytes = 5 * 1024 * 1024; // 5 MB

  static const int logoMaxWidth = 300;
  static const int logoMaxHeight = 150;
  static const int logoMaxBytes = 2 * 1024 * 1024; // 2 MB

  static ({int width, int height}) maxDimensionsFor(MediaPurpose purpose) {
    return switch (purpose) {
      MediaPurpose.logo => (width: logoMaxWidth, height: logoMaxHeight),
      MediaPurpose.product => (
        width: productMaxWidth,
        height: productMaxHeight,
      ),
    };
  }

  static int maxBytesFor(MediaPurpose purpose) {
    return switch (purpose) {
      MediaPurpose.logo => logoMaxBytes,
      MediaPurpose.product => productMaxBytes,
    };
  }

  /// Proportionally fits (`width`, `height`) inside (`maxWidth`, `maxHeight`)
  /// without ever upscaling. Both returned dimensions are at least `1`.
  static ({int width, int height}) fitInside({
    required int width,
    required int height,
    required int maxWidth,
    required int maxHeight,
  }) {
    if (width <= 0 || height <= 0) {
      return (width: 1, height: 1);
    }
    if (width <= maxWidth && height <= maxHeight) {
      return (width: width, height: height);
    }
    final scale = math.min(maxWidth / width, maxHeight / height);
    final scaledW = (width * scale).round().clamp(1, maxWidth);
    final scaledH = (height * scale).round().clamp(1, maxHeight);
    return (width: scaledW, height: scaledH);
  }

  static String contentTypeForKey(String key) {
    final lower = key.toLowerCase();
    if (lower.endsWith('.webp')) return 'image/webp';
    if (lower.endsWith('.png')) return 'image/png';
    if (lower.endsWith('.jpg') || lower.endsWith('.jpeg')) return 'image/jpeg';
    return 'image/webp';
  }

  static String extensionForContentType(String contentType) {
    switch (contentType.toLowerCase().split(';').first.trim()) {
      case 'image/png':
        return 'png';
      case 'image/jpeg':
        return 'jpg';
      default:
        return 'webp';
    }
  }
}

class PreparedMediaImage {
  const PreparedMediaImage({
    required this.bytes,
    required this.contentType,
    required this.extension,
    required this.width,
    required this.height,
  });

  final Uint8List bytes;
  final String contentType;
  final String extension;
  final int width;
  final int height;
}

class MediaSaveResult {
  const MediaSaveResult({
    required this.key,
    required this.uploadedToCloud,
    required this.width,
    required this.height,
    required this.sizeBytes,
  });

  final String key;
  final bool uploadedToCloud;
  final int width;
  final int height;
  final int sizeBytes;
}

abstract class MediaImagePicker {
  Future<Uint8List?> pickImageBytes(MediaImageSource source);
}

class PluginMediaImagePicker implements MediaImagePicker {
  PluginMediaImagePicker({ImagePicker? picker})
    : _picker = picker ?? ImagePicker();

  final ImagePicker _picker;

  @override
  Future<Uint8List?> pickImageBytes(MediaImageSource source) async {
    final file = await _picker.pickImage(
      source: source == MediaImageSource.camera
          ? ImageSource.camera
          : ImageSource.gallery,
    );
    if (file == null) return null;
    return file.readAsBytes();
  }
}

abstract class MediaImageProcessor {
  Future<PreparedMediaImage> process(
    Uint8List rawBytes, {
    required MediaPurpose purpose,
  });
}

/// Resizes and compresses images for storage/upload. Uses WebP via
/// `flutter_image_compress` on Android/iOS and falls back to PNG resizing via
/// `dart:ui` on desktop, web, or test environments.
class FlutterMediaImageProcessor implements MediaImageProcessor {
  const FlutterMediaImageProcessor({this.quality = 82});

  final int quality;

  static bool _isWebpMagic(Uint8List bytes) {
    return bytes.length >= 12 &&
        bytes[0] == 0x52 && // R
        bytes[1] == 0x49 && // I
        bytes[2] == 0x46 && // F
        bytes[3] == 0x46 && // F
        bytes[8] == 0x57 && // W
        bytes[9] == 0x45 && // E
        bytes[10] == 0x42 && // B
        bytes[11] == 0x50; // P
  }

  @override
  Future<PreparedMediaImage> process(
    Uint8List rawBytes, {
    required MediaPurpose purpose,
  }) async {
    if (rawBytes.isEmpty) {
      throw const MediaException('Berkas gambar kosong.');
    }

    final maxDim = MediaImageSpec.maxDimensionsFor(purpose);
    final maxBytes = MediaImageSpec.maxBytesFor(purpose);

    final ui.Codec probeCodec;
    try {
      probeCodec = await ui.instantiateImageCodec(rawBytes);
    } catch (_) {
      throw const MediaException('Format gambar tidak dapat dibaca.');
    }

    final int srcWidth;
    final int srcHeight;
    try {
      final probeFrame = await probeCodec.getNextFrame();
      srcWidth = probeFrame.image.width;
      srcHeight = probeFrame.image.height;
      probeFrame.image.dispose();
    } finally {
      probeCodec.dispose();
    }

    final target = MediaImageSpec.fitInside(
      width: srcWidth,
      height: srcHeight,
      maxWidth: maxDim.width,
      maxHeight: maxDim.height,
    );

    final canUseNativeCompressor =
        !kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.android ||
            defaultTargetPlatform == TargetPlatform.iOS);

    if (canUseNativeCompressor) {
      try {
        final compressed = await FlutterImageCompress.compressWithList(
          rawBytes,
          minWidth: target.width,
          minHeight: target.height,
          quality: quality,
          format: CompressFormat.webp,
        );
        if (compressed.isNotEmpty &&
            _isWebpMagic(compressed) &&
            compressed.length <= maxBytes) {
          return PreparedMediaImage(
            bytes: compressed,
            contentType: 'image/webp',
            extension: 'webp',
            width: target.width,
            height: target.height,
          );
        }
      } on MissingPluginException {
        // Fallback to dart:ui resize below.
      } on UnsupportedError {
        // Fallback to dart:ui resize below (also covers UnimplementedError).
      }
    }

    final resizeCodec = await ui.instantiateImageCodec(
      rawBytes,
      targetWidth: target.width,
      targetHeight: target.height,
    );
    try {
      final frame = await resizeCodec.getNextFrame();
      try {
        final byteData = await frame.image.toByteData(
          format: ui.ImageByteFormat.png,
        );
        if (byteData == null) {
          throw const MediaException('Gagal memproses gambar.');
        }
        final pngBytes = byteData.buffer.asUint8List(
          byteData.offsetInBytes,
          byteData.lengthInBytes,
        );
        if (pngBytes.length > maxBytes) {
          final maxMb = (maxBytes / (1024 * 1024)).floor();
          throw MediaException(
            'Ukuran gambar melebihi batas maksimal $maxMb MB.',
          );
        }
        return PreparedMediaImage(
          bytes: pngBytes,
          contentType: 'image/png',
          extension: 'png',
          width: frame.image.width,
          height: frame.image.height,
        );
      } finally {
        frame.image.dispose();
      }
    } finally {
      resizeCodec.dispose();
    }
  }
}

/// Manages picking, compressing, caching, uploading, and downloading product
/// photos and the store receipt logo via Cloudflare R2.
class MediaService extends ChangeNotifier {
  MediaService({
    required this._auth,
    CloudMediaApi? api,
    MediaCacheStore? cache,
    MediaImagePicker? picker,
    MediaImageProcessor? processor,
  }) : _api = api ?? CloudMediaApi(),
       _ownsApi = api == null,
       _cache = cache ?? MemoryMediaCacheStore(),
       _picker = picker ?? PluginMediaImagePicker(),
       _processor = processor ?? const FlutterMediaImageProcessor();

  static final RegExp _validKeyPattern = RegExp(
    r'^[a-z0-9_-]+\.(jpg|png|webp)$',
    caseSensitive: false,
  );

  final CloudAuthController _auth;
  final CloudMediaApi _api;
  final bool _ownsApi;
  final MediaCacheStore _cache;
  final MediaImagePicker _picker;
  final MediaImageProcessor _processor;
  final Map<String, Future<Uint8List?>> _inFlightDownloads = {};
  bool _disposed = false;

  static bool isLocalPendingKey(String? key) {
    return key != null && key.startsWith('local_');
  }

  static bool isValidKey(String? key) {
    if (key == null) return false;
    final trimmed = key.trim();
    return trimmed.isNotEmpty && _validKeyPattern.hasMatch(trimmed);
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  Uint8List? peekBytes(String? key) {
    if (!isValidKey(key)) return null;
    return _cache.peek(key!.trim());
  }

  Future<MediaSaveResult?> pickAndSaveImage({
    required MediaImageSource source,
    required MediaPurpose purpose,
  }) async {
    final raw = await _picker.pickImageBytes(source);
    if (raw == null) return null;
    final prepared = await _processor.process(raw, purpose: purpose);
    return savePreparedImage(prepared, purpose: purpose);
  }

  Future<MediaSaveResult> savePreparedImage(
    PreparedMediaImage prepared, {
    required MediaPurpose purpose,
  }) async {
    final session = _auth.session;
    if (session != null) {
      try {
        final uploaded = await _api.uploadImage(
          token: session.token,
          bytes: prepared.bytes,
          contentType: prepared.contentType,
          purpose: purpose.name,
        );
        await _cache.write(uploaded.key, prepared.bytes);
        _notify();
        return MediaSaveResult(
          key: uploaded.key,
          uploadedToCloud: true,
          width: prepared.width,
          height: prepared.height,
          sizeBytes: uploaded.sizeBytes > 0
              ? uploaded.sizeBytes
              : prepared.bytes.length,
        );
      } on CloudApiException catch (error) {
        if (error.isUnauthorized) {
          await _auth.handleUnauthorized();
        }
        // Offline / transient server errors fall back cleanly to local cache.
      } catch (_) {
        // Fall back to local cache so cashier flow never blocks.
      }
    }

    final safeId = newId().replaceAll('-', '');
    final localKey = 'local_${purpose.name}_$safeId.${prepared.extension}';
    await _cache.write(localKey, prepared.bytes);
    _notify();
    return MediaSaveResult(
      key: localKey,
      uploadedToCloud: false,
      width: prepared.width,
      height: prepared.height,
      sizeBytes: prepared.bytes.length,
    );
  }

  Future<Uint8List?> loadBytes(String? key) async {
    if (!isValidKey(key)) return null;
    final normalizedKey = key!.trim();

    final cached = await _cache.read(normalizedKey);
    if (cached != null) return cached;

    if (isLocalPendingKey(normalizedKey)) return null;
    final session = _auth.session;
    if (session == null) return null;

    final existingDownload = _inFlightDownloads[normalizedKey];
    if (existingDownload != null) return existingDownload;

    final future = _downloadAndCache(
      token: session.token,
      key: normalizedKey,
    );
    _inFlightDownloads[normalizedKey] = future;
    try {
      return await future;
    } finally {
      _inFlightDownloads.remove(normalizedKey);
    }
  }

  Future<Uint8List?> _downloadAndCache({
    required String token,
    required String key,
  }) async {
    try {
      final bytes = await _api.downloadMedia(token: token, key: key);
      if (bytes == null || bytes.isEmpty) return null;
      await _cache.write(key, bytes);
      _notify();
      return bytes;
    } on CloudApiException catch (error) {
      if (error.isUnauthorized) {
        await _auth.handleUnauthorized();
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  /// Finds any `local_*` image keys in SQLite (`products`, `product_variants`,
  /// `app_settings.receiptStoreLogoKey`), uploads their cached bytes to R2,
  /// updates SQLite + cache keys, and enqueues sync outbox entries.
  Future<int> uploadPendingLocalMedia(EcoRepositories repos) async {
    final session = _auth.session;
    if (session == null) return 0;

    final db = repos.db;
    final pendingProducts = await (db.select(
      db.products,
    )..where((t) => t.imageKey.like('local_%'))).get();
    final pendingVariants = await (db.select(
      db.productVariants,
    )..where((t) => t.imageKey.like('local_%'))).get();
    final pendingLogoRow = await (db.select(db.appSettings)
          ..where(
            (t) =>
                t.key.equals('receiptStoreLogoKey') & t.value.like('local_%'),
          ))
        .getSingleOrNull();

    final uniqueKeys = <String>{
      for (final row in pendingProducts)
        if (row.imageKey != null && isLocalPendingKey(row.imageKey))
          row.imageKey!,
      for (final row in pendingVariants)
        if (row.imageKey != null && isLocalPendingKey(row.imageKey))
          row.imageKey!,
      if (pendingLogoRow != null && isLocalPendingKey(pendingLogoRow.value))
        pendingLogoRow.value,
    };
    if (uniqueKeys.isEmpty) return 0;

    final keyMapping = <String, String>{};
    for (final localKey in uniqueKeys) {
      final bytes = await _cache.read(localKey);
      if (bytes == null || bytes.isEmpty) continue;
      final purpose = localKey.startsWith('local_logo_') ? 'logo' : 'product';
      final contentType = MediaImageSpec.contentTypeForKey(localKey);

      try {
        final uploaded = await _api.uploadImage(
          token: session.token,
          bytes: bytes,
          contentType: contentType,
          purpose: purpose,
        );
        await _cache.rename(localKey, uploaded.key);
        keyMapping[localKey] = uploaded.key;
      } on CloudApiException catch (error) {
        if (error.isUnauthorized) {
          await _auth.handleUnauthorized();
          break;
        }
        // Leave remaining keys pending for the next sync cycle.
      } catch (_) {
        // Leave key pending for retry.
      }
    }

    if (keyMapping.isEmpty) return 0;

    final ts = nowMs();
    final productsToPush = <String>{};

    await db.transaction(() async {
      for (final row in pendingProducts) {
        final mapped = keyMapping[row.imageKey];
        if (mapped == null) continue;
        await (db.update(db.products)..where((t) => t.id.equals(row.id))).write(
          ProductsCompanion(
            imageKey: Value(mapped),
            updatedAt: Value(ts),
          ),
        );
        productsToPush.add(row.id);
      }

      for (final row in pendingVariants) {
        final mapped = keyMapping[row.imageKey];
        if (mapped == null) continue;
        await (db.update(db.productVariants)
              ..where((t) => t.id.equals(row.id)))
            .write(
              ProductVariantsCompanion(
                imageKey: Value(mapped),
                updatedAt: Value(ts),
              ),
            );
        productsToPush.add(row.parentProductId);
      }

      for (final productId in productsToPush) {
        await recordSyncOutbox(
          db,
          entityType: 'products',
          entityId: productId,
          operation: 'UPSERT',
          payload: {'id': productId, 'updated_at': ts},
        );
      }
    });

    if (pendingLogoRow != null) {
      final mappedLogo = keyMapping[pendingLogoRow.value];
      if (mappedLogo != null) {
        await repos.settings.setValue('receiptStoreLogoKey', mappedLogo);
      }
    }

    _notify();
    return keyMapping.length;
  }

  @override
  void dispose() {
    _disposed = true;
    if (_ownsApi) {
      _api.close();
    }
    super.dispose();
  }
}
