import 'dart:convert';
import 'dart:ui' as ui;

import 'package:drift/native.dart';
import 'package:eco_pos/data/cloud/cloud_auth_controller.dart';
import 'package:eco_pos/data/cloud/cloud_media_api.dart';
import 'package:eco_pos/data/cloud/session_store.dart';
import 'package:eco_pos/data/local/app_database.dart';
import 'package:eco_pos/data/media/media_cache_store.dart';
import 'package:eco_pos/data/media/media_service.dart';
import 'package:eco_pos/data/repositories/repositories.dart';
import 'package:eco_pos/data/sync/cloud_sync_api.dart';
import 'package:eco_pos/data/sync/connectivity_monitor.dart';
import 'package:eco_pos/data/sync/sync_controller.dart';
import 'package:eco_pos/models.dart';
import 'package:eco_pos/screens/add_transaction_screen.dart';
import 'package:eco_pos/screens/edit_product_screen.dart';
import 'package:eco_pos/screens/products_screen.dart';
import 'package:eco_pos/screens/receipt_settings_screen.dart';
import 'package:eco_pos/state.dart';
import 'package:eco_pos/theme.dart';
import 'package:eco_pos/widgets/receipt_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'support/fake_cloud_auth_api.dart';
import 'support/fake_cloud_sync_server.dart';

class _FakeMediaPicker implements MediaImagePicker {
  _FakeMediaPicker(this.bytesToReturn);

  final Uint8List? bytesToReturn;
  MediaImageSource? lastSource;

  @override
  Future<Uint8List?> pickImageBytes(MediaImageSource source) async {
    lastSource = source;
    return bytesToReturn;
  }
}

class _PassthroughImageProcessor implements MediaImageProcessor {
  const _PassthroughImageProcessor();

  @override
  Future<PreparedMediaImage> process(
    Uint8List rawBytes, {
    required MediaPurpose purpose,
  }) async {
    return PreparedMediaImage(
      bytes: rawBytes,
      contentType: 'image/png',
      extension: 'png',
      width: 120,
      height: 120,
    );
  }
}

class _OnlineConnectivity implements ConnectivityMonitor {
  @override
  Future<bool> isOnline() async => true;

  @override
  Stream<bool> get onStatusChange => const Stream<bool>.empty();

  @override
  void dispose() {}
}

class _FakeR2Server {
  final Map<String, ({Uint8List bytes, String contentType, String purpose})>
  objects = {};
  int uploadCalls = 0;
  int downloadCalls = 0;
  int _seq = 0;

  http.Client createClient() {
    return MockClient((request) async {
      String header(String name) {
        final target = name.toLowerCase();
        for (final entry in request.headers.entries) {
          if (entry.key.toLowerCase() == target) return entry.value;
        }
        return '';
      }

      final auth = header('authorization');
      if (!auth.startsWith('Bearer ')) {
        return http.Response(
          jsonEncode({'error': 'UNAUTHORIZED', 'message': 'Unauthorized'}),
          401,
        );
      }

      if (request.method == 'POST' && request.url.path == '/media/upload') {
        uploadCalls += 1;
        _seq += 1;
        final purpose = request.url.queryParameters['purpose'] ?? 'product';
        final contentType =
            header('content-type').split(';').first.trim().isEmpty
            ? 'image/png'
            : header('content-type').split(';').first.trim();
        final ext = contentType == 'image/webp'
            ? 'webp'
            : contentType == 'image/jpeg'
            ? 'jpg'
            : 'png';
        final key = '${purpose}_r2_$_seq.$ext';
        final bytes = Uint8List.fromList(request.bodyBytes);
        objects[key] = (
          bytes: bytes,
          contentType: contentType,
          purpose: purpose,
        );
        return http.Response(
          jsonEncode({
            'key': key,
            'url': '/media/$key',
            'contentType': contentType,
            'sizeBytes': bytes.length,
            'createdAt': 1000 + _seq,
          }),
          201,
        );
      }

      if (request.method == 'GET' && request.url.path.startsWith('/media/')) {
        downloadCalls += 1;
        final key = Uri.decodeComponent(
          request.url.path.substring('/media/'.length),
        );
        final obj = objects[key];
        if (obj == null) {
          return http.Response(
            jsonEncode({'error': 'MEDIA_NOT_FOUND', 'message': 'Not found'}),
            404,
          );
        }
        return http.Response.bytes(
          obj.bytes,
          200,
          headers: {'content-type': obj.contentType},
        );
      }

      return http.Response('{}', 404);
    });
  }
}

final Uint8List _sample1x1Png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==',
);

Future<Uint8List> _createSolidPng(int width, int height, Color color) async {
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder);
  final paint = ui.Paint()..color = color;
  canvas.drawRect(
    ui.Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()),
    paint,
  );
  final picture = recorder.endRecording();
  final image = await picture.toImage(width, height);
  try {
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    return data!.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
  } finally {
    image.dispose();
    picture.dispose();
  }
}

Future<({int width, int height})> _decodeDimensions(Uint8List bytes) async {
  final codec = await ui.instantiateImageCodec(bytes);
  try {
    final frame = await codec.getNextFrame();
    try {
      return (width: frame.image.width, height: frame.image.height);
    } finally {
      frame.image.dispose();
    }
  } finally {
    codec.dispose();
  }
}

Future<void> _loadFonts() async {
  final loader = FontLoader('Roboto')
    ..addFont(rootBundle.load('assets/fonts/Roboto-Light.ttf'))
    ..addFont(rootBundle.load('assets/fonts/Roboto-Regular.ttf'))
    ..addFont(rootBundle.load('assets/fonts/Roboto-Medium.ttf'))
    ..addFont(rootBundle.load('assets/fonts/Roboto-Bold.ttf'))
    ..addFont(rootBundle.load('assets/fonts/Roboto-Black.ttf'));
  await loader.load();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(_loadFonts);

  test('MediaImageSpec.fitInside menjaga rasio tanpa upscale', () {
    expect(
      MediaImageSpec.fitInside(
        width: 1000,
        height: 1000,
        maxWidth: MediaImageSpec.logoMaxWidth,
        maxHeight: MediaImageSpec.logoMaxHeight,
      ),
      (width: 150, height: 150),
    );
    expect(
      MediaImageSpec.fitInside(
        width: 1200,
        height: 400,
        maxWidth: MediaImageSpec.logoMaxWidth,
        maxHeight: MediaImageSpec.logoMaxHeight,
      ),
      (width: 300, height: 100),
    );
    expect(
      MediaImageSpec.fitInside(
        width: 300,
        height: 900,
        maxWidth: MediaImageSpec.logoMaxWidth,
        maxHeight: MediaImageSpec.logoMaxHeight,
      ),
      (width: 50, height: 150),
    );
    expect(
      MediaImageSpec.fitInside(
        width: 200,
        height: 100,
        maxWidth: MediaImageSpec.logoMaxWidth,
        maxHeight: MediaImageSpec.logoMaxHeight,
      ),
      (width: 200, height: 100),
    );
    expect(
      MediaImageSpec.fitInside(
        width: 1600,
        height: 1200,
        maxWidth: MediaImageSpec.productMaxWidth,
        maxHeight: MediaImageSpec.productMaxHeight,
      ),
      (width: 800, height: 600),
    );
  });

  test('FlutterMediaImageProcessor mengecilkan logo <= 300x150 px', () async {
    final source = await _createSolidPng(600, 400, const Color(0xFF4CAF50));
    const processor = FlutterMediaImageProcessor();

    final prepared = await processor.process(
      source,
      purpose: MediaPurpose.logo,
    );
    final dims = await _decodeDimensions(prepared.bytes);

    expect(dims.width, 225);
    expect(dims.height, 150);
    expect(dims.width <= MediaImageSpec.logoMaxWidth, isTrue);
    expect(dims.height <= MediaImageSpec.logoMaxHeight, isTrue);
    expect(prepared.contentType, anyOf('image/png', 'image/webp'));
  });

  test(
    'MediaService online upload menyimpan cache & perangkat kedua mengunduh dari R2',
    () async {
      final png = await _createSolidPng(120, 120, const Color(0xFF2E7D32));
      final r2 = _FakeR2Server();

      final sessionStoreA = InMemorySessionStore();
      await sessionStoreA.write(
        jsonEncode(sampleCloudSession(token: 'tok-a').toJson()),
      );
      final authA = CloudAuthController(
        api: FakeCloudAuthApi(),
        sessionStore: sessionStoreA,
      );
      await authA.restoreSession();

      final mediaA = MediaService(
        auth: authA,
        api: CloudMediaApi(client: r2.createClient(), baseUrl: 'https://r2.test'),
        cache: MemoryMediaCacheStore(),
        picker: _FakeMediaPicker(png),
      );

      final result = await mediaA.pickAndSaveImage(
        source: MediaImageSource.gallery,
        purpose: MediaPurpose.product,
      );
      expect(result, isNotNull);
      expect(result!.uploadedToCloud, isTrue);
      expect(result.key, 'product_r2_1.png');
      expect(r2.uploadCalls, 1);

      // Membaca ulang harus memakai cache lokal tanpa GET ke server.
      final cachedA = await mediaA.loadBytes(result.key);
      expect(cachedA, isNotNull);
      expect(r2.downloadCalls, 0);

      // Perangkat B mengunduh gambar dari R2 sekali lalu menyimpannya di cache.
      final sessionStoreB = InMemorySessionStore();
      await sessionStoreB.write(
        jsonEncode(
          sampleCloudSession(token: 'tok-b', deviceId: 'device-2').toJson(),
        ),
      );
      final authB = CloudAuthController(
        api: FakeCloudAuthApi(),
        sessionStore: sessionStoreB,
      );
      await authB.restoreSession();

      final mediaB = MediaService(
        auth: authB,
        api: CloudMediaApi(client: r2.createClient(), baseUrl: 'https://r2.test'),
        cache: MemoryMediaCacheStore(),
      );

      final downloadedB = await mediaB.loadBytes(result.key);
      expect(downloadedB, isNotNull);
      expect(r2.downloadCalls, 1);

      final cachedB = await mediaB.loadBytes(result.key);
      expect(cachedB, isNotNull);
      expect(r2.downloadCalls, 1);

      mediaA.dispose();
      mediaB.dispose();
      authA.dispose();
      authB.dispose();
    },
  );

  test(
    'gambar produk & logo offline otomatis diunggah ke R2 sebelum sync push',
    () async {
      final png = await _createSolidPng(400, 200, const Color(0xFF1B5E20));
      final db = AppDatabase.forTesting(NativeDatabase.memory());
      addTearDown(db.close);
      final repos = EcoRepositories(db);

      final fakeSync = FakeCloudSyncServer()
        ..registerToken(
          'token-login',
          storeId: 'store-1',
          deviceId: 'device-login',
        );
      final r2 = _FakeR2Server();

      // Awalnya belum login (offline mode).
      final authApi = FakeCloudAuthApi();
      final auth = CloudAuthController(
        api: authApi,
        sessionStore: InMemorySessionStore(),
      );
      final media = MediaService(
        auth: auth,
        api: CloudMediaApi(client: r2.createClient(), baseUrl: 'https://r2.test'),
        cache: MemoryMediaCacheStore(),
        picker: _FakeMediaPicker(png),
      );
      final sync = SyncController(
        auth: auth,
        repositories: repos,
        api: CloudSyncApi(
          client: fakeSync.createHttpClient(),
          baseUrl: 'https://sync.test',
        ),
        connectivity: _OnlineConnectivity(),
        onBeforePush: media.uploadPendingLocalMedia,
      );
      final state = EcoState(
        repositories: repos,
        auth: auth,
        sync: sync,
        media: media,
      );
      await state.initialize(seedDemoData: false);

      final savedProdImg = await media.pickAndSaveImage(
        source: MediaImageSource.gallery,
        purpose: MediaPurpose.product,
      );
      final savedLogo = await media.pickAndSaveImage(
        source: MediaImageSource.gallery,
        purpose: MediaPurpose.logo,
      );
      expect(savedProdImg!.uploadedToCloud, isFalse);
      expect(savedLogo!.uploadedToCloud, isFalse);
      expect(savedProdImg.key, startsWith('local_product_'));
      expect(savedLogo.key, startsWith('local_logo_'));

      state.addProduct(
        Product(
          id: 'prod-img-1',
          name: 'Kopi Susu',
          sku: 'KPS-1',
          category: 'Tanpa Kategori',
          price: 15000,
          imageKey: savedProdImg.key,
        ),
      );
      state.setSetting(() {
        state.receiptStoreLogoKey = savedLogo.key;
      });
      await state.flushPendingWrites();

      // Masuk ke akun cloud lalu jalankan sync.
      final session = sampleCloudSession(token: 'tok-sync');
      authApi.session = session;
      await auth.login(
        email: session.store.email,
        password: 'password123',
        deviceName: 'Perangkat Kasir',
      );

      final syncResult = await sync.syncNow(manual: true);
      expect(syncResult.success, isTrue);
      expect(r2.uploadCalls, 2);

      final updatedProd = await repos.products.getById('prod-img-1');
      final updatedLogo = await repos.settings.getString('receiptStoreLogoKey');
      expect(updatedProd?.imageKey, startsWith('product_r2_'));
      expect(updatedLogo, startsWith('logo_r2_'));

      // Pastikan server menerima key R2, bukan key `local_*`.
      final serverProd = fakeSync.rowsFor('products').firstWhere(
        (row) => row['id'] == 'prod-img-1',
      );
      final serverLogo = fakeSync.rowsFor('app_settings').firstWhere(
        (row) => row['key'] == 'receiptStoreLogoKey',
      );
      expect(serverProd['image_key'], updatedProd?.imageKey);
      expect(serverLogo['value'], updatedLogo);

      state.dispose();
    },
  );

  testWidgets(
    'EditProductScreen memilih gambar, lalu tampil di ProductsScreen & AddTransactionScreen',
    (tester) async {
      final png = _sample1x1Png;
      final auth = CloudAuthController(
        api: FakeCloudAuthApi(),
        sessionStore: InMemorySessionStore(),
      );
      final media = MediaService(
        auth: auth,
        cache: MemoryMediaCacheStore(),
        picker: _FakeMediaPicker(png),
        processor: const _PassthroughImageProcessor(),
      );
      final state = EcoState(auth: auth, media: media);
      addTearDown(state.dispose);

      await tester.pumpWidget(
        EcoScope(
          state: state,
          child: MaterialApp(
            theme: buildEcoTheme(),
            home: Builder(
              builder: (ctx) => Scaffold(
                body: Center(
                  child: ElevatedButton(
                    onPressed: () => Navigator.of(ctx).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const EditProductScreen(),
                      ),
                    ),
                    child: const Text('Buka Produk'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Buka Produk'));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.widgetWithText(TextField, 'Masukkan nama produk'),
        'Matcha Latte',
      );
      await tester.ensureVisible(find.byKey(const ValueKey('pick-product-image')));
      await tester.tap(find.byKey(const ValueKey('pick-product-image')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('media-source-gallery')));
      await tester.pumpAndSettle();

      expect(find.byType(Image), findsOneWidget);

      // Lanjut INFO -> HARGA -> PILIHAN -> SIMPAN
      await tester.tap(find.text('LANJUT'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('LANJUT'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('SIMPAN'));
      await tester.pumpAndSettle();

      final saved = state.products.firstWhere((p) => p.name == 'Matcha Latte');
      expect(saved.imageKey, isNotNull);
      expect(saved.imageKey, startsWith('local_product_'));

      // Verifikasi thumbnail tampil di ProductsScreen
      await tester.pumpWidget(
        EcoScope(
          state: state,
          child: MaterialApp(
            key: const ValueKey('products-app'),
            theme: buildEcoTheme(),
            home: const Scaffold(body: ProductsScreen()),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(Image), findsOneWidget);

      // Verifikasi thumbnail tampil di AddTransactionScreen
      await tester.pumpWidget(
        EcoScope(
          state: state,
          child: MaterialApp(
            key: const ValueKey('add-trx-app'),
            theme: buildEcoTheme(),
            home: const AddTransactionScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(Image), findsOneWidget);
    },
  );

  testWidgets(
    'ReceiptSettingsScreen memilih logo toko, tampil di preview & ReceiptDialog',
    (tester) async {
      final png = _sample1x1Png;
      final auth = CloudAuthController(
        api: FakeCloudAuthApi(),
        sessionStore: InMemorySessionStore(),
      );
      final media = MediaService(
        auth: auth,
        cache: MemoryMediaCacheStore(),
        picker: _FakeMediaPicker(png),
        processor: const _PassthroughImageProcessor(),
      );
      final state = EcoState(auth: auth, media: media);
      addTearDown(state.dispose);

      await tester.pumpWidget(
        EcoScope(
          state: state,
          child: MaterialApp(
            theme: buildEcoTheme(),
            home: Builder(
              builder: (ctx) => Scaffold(
                body: Center(
                  child: ElevatedButton(
                    onPressed: () => Navigator.of(ctx).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const ReceiptSettingsScreen(),
                      ),
                    ),
                    child: const Text('Buka Struk Settings'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Buka Struk Settings'));
      await tester.pumpAndSettle();

      // Pindah ke tab ATAS
      await tester.tap(find.text('ATAS'));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('pick-store-logo')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('media-source-gallery')));
      await tester.pumpAndSettle();

      expect(find.byType(Image), findsOneWidget);

      // Pindah ke tab LIHAT CONTOH dan pastikan logo tampil di preview struk
      await tester.tap(find.text('LIHAT CONTOH'));
      await tester.pumpAndSettle();
      expect(find.byType(Image), findsWidgets);

      // SIMPAN
      await tester.tap(find.text('SIMPAN'));
      await tester.pumpAndSettle();

      expect(state.receiptStoreLogoKey, startsWith('local_logo_'));

      // Pastikan ReceiptDialog juga menampilkan logo toko
      final record = TransactionRecord(
        id: 'trx-logo-1',
        invoice: 'IN/TEST/001',
        items: [CartItem(product: state.products.first, qty: 1)],
        paid: state.products.first.price,
        method: 'Cash',
        createdAt: DateTime(2027, 1, 2, 10, 0),
      );
      await tester.pumpWidget(
        EcoScope(
          state: state,
          child: MaterialApp(
            key: const ValueKey('receipt-dialog-app'),
            theme: buildEcoTheme(),
            home: Builder(
              builder: (ctx) => Scaffold(
                body: Center(
                  child: ElevatedButton(
                    onPressed: () => showReceiptDialog(ctx, record),
                    child: const Text('Buka Struk'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Buka Struk'));
      await tester.pumpAndSettle();
      expect(find.byType(Image), findsOneWidget);
    },
  );
}
