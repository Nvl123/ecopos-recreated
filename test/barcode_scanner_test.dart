import 'package:eco_pos/data/hardware/barcode_scan_service.dart';
import 'package:eco_pos/models.dart';
import 'package:eco_pos/screens/add_customer_screen.dart';
import 'package:eco_pos/screens/add_transaction_screen.dart';
import 'package:eco_pos/screens/barcode_scanner_screen.dart';
import 'package:eco_pos/screens/edit_product_screen.dart';
import 'package:eco_pos/state.dart';
import 'package:eco_pos/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeFeedbackPlayer implements ScanFeedbackPlayer {
  int beepCount = 0;

  @override
  Future<void> playSuccessBeep() async {
    beepCount += 1;
  }
}

class _FakeScanHandler implements BarcodeScanHandler {
  _FakeScanHandler(this.nextCode);

  String? nextCode;
  int calls = 0;
  bool? lastPlaySound;
  String? lastTitle;

  @override
  Future<String?> scanBarcode(
    BuildContext context, {
    required String title,
    String? subtitle,
    required bool playSound,
  }) async {
    calls += 1;
    lastTitle = title;
    lastPlaySound = playSound;
    return nextCode;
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

Future<void> _pumpWithState(
  WidgetTester tester, {
  required EcoState state,
  required Widget home,
}) async {
  tester.view.physicalSize = const Size(360, 720);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    EcoScope(
      state: state,
      child: MaterialApp(theme: buildEcoTheme(), home: home),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(_loadFonts);

  group('BarcodeMatcher', () {
    const variant = ProductVariant(
      id: 'v-1',
      name: 'Large',
      sku: 'KP-L',
      barcode: '8990002',
      price: 20000,
    );
    const product = Product(
      id: 'p-1',
      name: 'Kopi Susu',
      sku: 'KP-01',
      barcode: '8990001',
      category: 'Minuman',
      price: 15000,
      hasVariants: true,
      variants: [variant],
    );
    const customers = [
      Customer(id: 'c-1', name: 'Budi', barcode: 'CUST-001'),
    ];

    test('matches product barcode, variant barcode, SKU fallback, and customer', () {
      final byProd = BarcodeMatcher.findProduct([product], ' 8990001 ');
      expect(byProd?.product.id, 'p-1');
      expect(byProd?.variant, isNull);

      final byVar = BarcodeMatcher.findProduct([product], '8990002');
      expect(byVar?.product.id, 'p-1');
      expect(byVar?.variant?.id, 'v-1');

      final bySku = BarcodeMatcher.findProduct([product], 'kp-01');
      expect(bySku?.product.id, 'p-1');
      expect(bySku?.variant, isNull);

      final byVarSku = BarcodeMatcher.findProduct([product], 'kp-l');
      expect(byVarSku?.variant?.id, 'v-1');

      expect(BarcodeMatcher.findProduct([product], '999999'), isNull);
      expect(BarcodeMatcher.findProduct([product], '   '), isNull);

      expect(BarcodeMatcher.findCustomer(customers, 'cust-001')?.id, 'c-1');
      expect(BarcodeMatcher.findCustomer(customers, 'UNKNOWN'), isNull);
    });
  });

  group('BarcodeScannerScreen', () {
    testWidgets('plays sound once when playSound is true and guards duplicates', (
      tester,
    ) async {
      final feedback = _FakeFeedbackPlayer();
      String? result;

      await tester.pumpWidget(
        MaterialApp(
          theme: buildEcoTheme(),
          home: Builder(
            builder: (context) => Scaffold(
              body: ElevatedButton(
                onPressed: () async {
                  result = await Navigator.of(context).push<String>(
                    MaterialPageRoute(
                      builder: (_) => BarcodeScannerScreen(
                        playSound: true,
                        feedbackPlayer: feedback,
                        scannerViewBuilder: (context, onDetected) => Center(
                          child: ElevatedButton(
                            key: const ValueKey('simulate-detect'),
                            onPressed: () {
                              onDetected(' 899123456 ');
                              onDetected('899999999');
                            },
                            child: const Text('Detect'),
                          ),
                        ),
                      ),
                    ),
                  );
                },
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.volume_up_rounded), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('simulate-detect')));
      await tester.pumpAndSettle();

      expect(result, '899123456');
      expect(feedback.beepCount, 1);
    });

    testWidgets('skips sound when playSound is false and supports manual input', (
      tester,
    ) async {
      final feedback = _FakeFeedbackPlayer();
      String? result;

      await tester.pumpWidget(
        MaterialApp(
          theme: buildEcoTheme(),
          home: Builder(
            builder: (context) => Scaffold(
              body: ElevatedButton(
                onPressed: () async {
                  result = await Navigator.of(context).push<String>(
                    MaterialPageRoute(
                      builder: (_) => BarcodeScannerScreen(
                        playSound: false,
                        feedbackPlayer: feedback,
                        scannerViewBuilder: (_, _) => const SizedBox.shrink(),
                      ),
                    ),
                  );
                },
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.volume_off_rounded), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('scanner-manual-input')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('scanner-manual-field')),
        'MANUAL-77',
      );
      await tester.tap(find.byKey(const ValueKey('scanner-manual-submit')));
      await tester.pumpAndSettle();

      expect(result, 'MANUAL-77');
      expect(feedback.beepCount, 0);
    });
  });

  group('Screen scanner wiring', () {
    testWidgets('AddTransactionScreen adds product/variant and handles unknown barcode', (
      tester,
    ) async {
      final state = EcoState();
      addTearDown(state.dispose);
      const variant = ProductVariant(
        id: 'v-scan',
        name: 'Botol Besar',
        barcode: '8995552',
        price: 18000,
      );
      const product = Product(
        id: 'p-scan',
        name: 'Teh Scan',
        sku: 'TS-1',
        barcode: '8995551',
        category: 'Tanpa Kategori',
        price: 10000,
        hasVariants: true,
        variants: [variant],
      );
      state.addProduct(product);
      state.scanSound = false;

      final handler = _FakeScanHandler('8995552');
      await _pumpWithState(
        tester,
        state: state,
        home: AddTransactionScreen(scanHandler: handler),
      );

      await tester.tap(find.byKey(const ValueKey('scan-transaction-barcode')));
      await tester.pumpAndSettle();
      expect(handler.calls, 1);
      expect(handler.lastPlaySound, isFalse);
      expect(state.cart, hasLength(1));
      expect(state.cart.single.variant?.id, 'v-scan');
      expect(find.textContaining('Botol Besar'), findsWidgets);

      // Unknown barcode populates search field & shows snackbar.
      handler.nextCode = '000UNKNOWN';
      await tester.tap(find.byKey(const ValueKey('scan-transaction-barcode')));
      await tester.pumpAndSettle();
      expect(find.text('000UNKNOWN'), findsOneWidget);
      expect(
        find.textContaining('Produk dengan barcode "000UNKNOWN" tidak ditemukan'),
        findsOneWidget,
      );
    });

    testWidgets('EditProductScreen fills and saves scanned barcode', (
      tester,
    ) async {
      final state = EcoState();
      addTearDown(state.dispose);
      final existing = state.products.first;
      final handler = _FakeScanHandler('899777888');

      await _pumpWithState(
        tester,
        state: state,
        home: EditProductScreen(product: existing, scanHandler: handler),
      );

      final scanBtn = find.byKey(const ValueKey('scan-product-barcode'));
      await tester.ensureVisible(scanBtn);
      await tester.pumpAndSettle();
      await tester.tap(scanBtn);
      await tester.pumpAndSettle();

      expect(handler.calls, 1);
      expect(handler.lastPlaySound, isTrue);
      expect(find.text('899777888'), findsOneWidget);

      await tester.tap(find.text('LANJUT'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('LANJUT'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('SIMPAN'));
      await tester.pumpAndSettle();

      final updated = state.products.firstWhere((p) => p.id == existing.id);
      expect(updated.barcode, '899777888');
    });

    testWidgets('AddCustomerScreen fills and saves scanned barcode', (
      tester,
    ) async {
      final state = EcoState();
      addTearDown(state.dispose);
      final handler = _FakeScanHandler('CUST-9988');

      await _pumpWithState(
        tester,
        state: state,
        home: AddCustomerScreen(scanHandler: handler),
      );

      await tester.enterText(find.byType(TextField).first, 'Pelanggan Scan');
      final scanBtn = find.byKey(const ValueKey('scan-customer-barcode'));
      await tester.ensureVisible(scanBtn);
      await tester.pumpAndSettle();
      await tester.tap(scanBtn);
      await tester.pumpAndSettle();

      expect(handler.calls, 1);
      expect(find.text('CUST-9988'), findsOneWidget);

      await tester.tap(find.text('SIMPAN'));
      await tester.pumpAndSettle();

      expect(
        state.customers.any(
          (c) => c.name == 'Pelanggan Scan' && c.barcode == 'CUST-9988',
        ),
        isTrue,
      );
    });
  });
}
