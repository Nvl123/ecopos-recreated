import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../state.dart';
import '../theme.dart';
import 'common.dart';

enum MediaSourceChoice { camera, gallery, remove }

/// Bottom sheet letting the cashier pick a photo from camera, gallery,
/// or remove the currently selected image.
Future<MediaSourceChoice?> showMediaSourceSheet(
  BuildContext context, {
  required String title,
  required bool hasExistingImage,
}) {
  return showModalBottomSheet<MediaSourceChoice>(
    context: context,
    backgroundColor: Colors.transparent,
    builder: (ctx) => EcoSheetShell(
      padding: const EdgeInsets.fromLTRB(18, 4, 18, 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            title,
            style: ecoText(
              size: 17,
              weight: FontWeight.w700,
              color: const Color(0xFF4D4D4D),
            ),
          ),
          const SizedBox(height: 8),
          ListTile(
            key: const ValueKey('media-source-camera'),
            dense: true,
            contentPadding: EdgeInsets.zero,
            leading: const Icon(
              Icons.photo_camera_rounded,
              color: EcoColors.greenDeep,
            ),
            title: Text(
              'Ambil dari Kamera',
              style: ecoText(size: 15, color: EcoColors.textDark),
            ),
            onTap: () => Navigator.of(ctx).pop(MediaSourceChoice.camera),
          ),
          ListTile(
            key: const ValueKey('media-source-gallery'),
            dense: true,
            contentPadding: EdgeInsets.zero,
            leading: const Icon(
              Icons.photo_library_rounded,
              color: EcoColors.greenDeep,
            ),
            title: Text(
              'Pilih dari Galeri',
              style: ecoText(size: 15, color: EcoColors.textDark),
            ),
            onTap: () => Navigator.of(ctx).pop(MediaSourceChoice.gallery),
          ),
          if (hasExistingImage)
            ListTile(
              key: const ValueKey('media-source-remove'),
              dense: true,
              contentPadding: EdgeInsets.zero,
              leading: const Icon(
                Icons.delete_outline_rounded,
                color: Color(0xFFD9534F),
              ),
              title: Text(
                'Hapus Gambar',
                style: ecoText(
                  size: 15,
                  weight: FontWeight.w700,
                  color: const Color(0xFFD9534F),
                ),
              ),
              onTap: () => Navigator.of(ctx).pop(MediaSourceChoice.remove),
            ),
        ],
      ),
    ),
  );
}

/// Renders a cached/R2 media image for [imageKey], falling back to
/// [fallbackBuilder] whenever empty, missing, or still loading.
class EcoMediaImage extends StatefulWidget {
  const EcoMediaImage({
    super.key,
    required this.imageKey,
    this.width,
    this.height,
    this.fit = BoxFit.cover,
    this.borderRadius,
    required this.fallbackBuilder,
  });

  final String? imageKey;
  final double? width;
  final double? height;
  final BoxFit fit;
  final BorderRadius? borderRadius;
  final WidgetBuilder fallbackBuilder;

  @override
  State<EcoMediaImage> createState() => _EcoMediaImageState();
}

class _EcoMediaImageState extends State<EcoMediaImage> {
  Uint8List? _bytes;
  String? _loadedKey;
  bool _lastSignedIn = false;
  EcoState? _ecoState;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final nextState = EcoScope.of(context);
    if (_ecoState != nextState) {
      _ecoState?.media.removeListener(_onMediaChanged);
      _ecoState = nextState;
      _ecoState!.media.addListener(_onMediaChanged);
    }
    final signedIn = nextState.auth.isSignedIn;
    final keyChanged = widget.imageKey != _loadedKey;
    final authBecameSignedIn = signedIn && !_lastSignedIn;
    _lastSignedIn = signedIn;

    if (keyChanged || (authBecameSignedIn && _bytes == null)) {
      _loadCurrentKey();
    }
  }

  @override
  void didUpdateWidget(covariant EcoMediaImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.imageKey != widget.imageKey) {
      _loadCurrentKey();
    }
  }

  @override
  void dispose() {
    _ecoState?.media.removeListener(_onMediaChanged);
    super.dispose();
  }

  void _onMediaChanged() {
    if (!mounted) return;
    final key = widget.imageKey?.trim();
    if (key == null || key.isEmpty) return;
    final peeked = _ecoState?.media.peekBytes(key);
    if (peeked != null && peeked != _bytes) {
      setState(() {
        _bytes = peeked;
        _loadedKey = key;
      });
    }
  }

  void _loadCurrentKey() {
    final media = _ecoState?.media;
    final key = widget.imageKey?.trim();
    if (media == null || key == null || key.isEmpty) {
      _loadedKey = key;
      _bytes = null;
      return;
    }

    final peeked = media.peekBytes(key);
    _loadedKey = key;
    _bytes = peeked;
    if (peeked != null) return;

    unawaited(
      media.loadBytes(key).then((loaded) {
        if (!mounted || widget.imageKey?.trim() != key || loaded == null) {
          return;
        }
        setState(() {
          _bytes = loaded;
        });
      }),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bytes = _bytes;
    if (bytes == null || bytes.isEmpty) {
      return widget.fallbackBuilder(context);
    }

    Widget image = Image.memory(
      bytes,
      width: widget.width,
      height: widget.height,
      fit: widget.fit,
      gaplessPlayback: true,
      errorBuilder: (_, _, _) => widget.fallbackBuilder(context),
    );
    if (widget.borderRadius != null) {
      image = ClipRRect(
        borderRadius: widget.borderRadius!,
        child: image,
      );
    }
    return image;
  }
}
