import 'package:drift/native.dart';
import 'package:eco_pos/data/local/app_database.dart';
import 'package:eco_pos/data/repositories/repositories.dart';
import 'package:eco_pos/domain/pricing_calculator.dart';
import 'package:eco_pos/main.dart';
import 'package:eco_pos/models.dart';
import 'package:eco_pos/state.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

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
  setUpAll(_loadFonts);

  const itemA = Product(
    id: 'pa',
    name: 'Kopi Susu',
    sku: 'KS1',
    category: 'Minuman',
    price: 20000,
    costPrice: 12000,
  );
  const itemB = Product(
    id: 'pb',
    name: 'Roti Bakar',
    sku: 'RB1',
    category: 'Makanan',
    price: 10000,
    costPrice: 4000,
  );

  group('PricingCalculator', () {
    test('menghitung subtotal, modal, dan laba sederhana', () {
      final result = PricingCalculator.calculate(
        PricingInput(
          items: [
            CartItem(product: itemA, qty: 2), // 40.000, modal 24.000
            CartItem(product: itemB, qty: 1), // 10.000, modal 4.000
          ],
        ),
      );

      expect(result.subtotal, 50000);
      expect(result.discountAmount, 0);
      expect(result.serviceFee, 0);
      expect(result.taxAmount, 0);
      expect(result.grandTotal, 50000);
      expect(result.netRevenue, 50000);
      expect(result.totalCost, 28000);
      expect(result.netProfit, 22000);
      expect(result.hasAdjustments, isFalse);
    });

    test('diskon tetap dialokasikan proporsional dan di-clamp ke subtotal', () {
      final items = [
        CartItem(product: itemA, qty: 1), // 20.000
        CartItem(product: itemB, qty: 1), // 10.000
      ];

      final fixed = PricingCalculator.calculate(
        PricingInput(
          items: items,
          discount: const DiscountItem(id: 'd1', name: 'Potongan', value: 10000),
        ),
      );
      expect(fixed.discountAmount, 10000);
      expect(fixed.discountedSubtotal, 20000);
      expect(
        fixed.lineItems.fold<int>(0, (s, l) => s + l.discountAmount),
        10000,
      );
      expect(fixed.lineItems[0].discountAmount, 6667);
      expect(fixed.lineItems[1].discountAmount, 3333);

      // Melebihi subtotal -> di-clamp ke 30.000.
      final clamped = PricingCalculator.calculate(
        PricingInput(
          items: items,
          discount: const DiscountItem(id: 'd2', name: 'Besar', value: 99999),
        ),
      );
      expect(clamped.discountAmount, 30000);
      expect(clamped.grandTotal, 0);
      expect(clamped.netProfit, -16000);
    });

    test('diskon persen seluruh keranjang', () {
      final result = PricingCalculator.calculate(
        PricingInput(
          items: [
            CartItem(product: itemA, qty: 2), // 40.000
            CartItem(product: itemB, qty: 1), // 10.000
          ],
          discount: const DiscountItem(
            id: 'dp',
            name: '10%',
            isPercent: true,
            value: 10,
          ),
        ),
      );

      expect(result.discountAmount, 5000);
      expect(result.lineItems[0].discountAmount, 4000);
      expect(result.lineItems[1].discountAmount, 1000);
      expect(result.grandTotal, 45000);
      expect(result.netProfit, 17000);
    });

    test('diskon per produk terpilih (persen, tetap, tidak cocok, clamp)', () {
      final items = [
        CartItem(product: itemA, qty: 2), // 40.000
        CartItem(product: itemB, qty: 1), // 10.000
      ];

      final pct = PricingCalculator.calculate(
        PricingInput(
          items: items,
          discount: const DiscountItem(
            id: 'r1',
            name: 'Promo Kopi',
            isPercent: true,
            value: 25,
            restrictToProducts: true,
            productIds: ['pa'],
          ),
        ),
      );
      expect(pct.discountAmount, 10000);
      expect(pct.lineItems[0].discountAmount, 10000);
      expect(pct.lineItems[1].discountAmount, 0);
      expect(pct.itemDiscounts, {'pa': 10000});

      final fixedClamped = PricingCalculator.calculate(
        PricingInput(
          items: items,
          discount: const DiscountItem(
            id: 'r2',
            name: 'Promo Roti',
            value: 50000,
            restrictToProducts: true,
            productIds: ['pb'],
          ),
        ),
      );
      expect(fixedClamped.discountAmount, 10000);
      expect(fixedClamped.lineItems[0].discountAmount, 0);
      expect(fixedClamped.lineItems[1].discountAmount, 10000);

      final none = PricingCalculator.calculate(
        PricingInput(
          items: items,
          discount: const DiscountItem(
            id: 'r3',
            name: 'Tidak cocok',
            value: 5000,
            restrictToProducts: true,
            productIds: ['other'],
          ),
        ),
      );
      expect(none.discountAmount, 0);
    });

    test('kombinasi pajak eksklusif includeShippingInTax x includeServiceInTax',
        () {
      final items = [CartItem(product: itemA, qty: 5)]; // 100.000, modal 60.000
      const shipping = 10000;
      const servicePct = 5; // 5.000
      const taxPct = 10;

      // false, false -> taxableBase = 100.000 -> tax 10.000
      final ff = PricingCalculator.calculate(
        PricingInput(
          items: items,
          shippingFee: shipping,
          serviceFeePercent: servicePct,
          taxPercent: taxPct,
          includeShippingInTax: false,
          includeServiceInTax: false,
        ),
      );
      expect(ff.taxableBase, 100000);
      expect(ff.taxAmount, 10000);
      expect(ff.grandTotal, 125000);
      expect(ff.netRevenue, 115000);
      expect(ff.netProfit, 55000);

      // true, false -> taxableBase = 110.000 -> tax 11.000
      final tf = PricingCalculator.calculate(
        PricingInput(
          items: items,
          shippingFee: shipping,
          serviceFeePercent: servicePct,
          taxPercent: taxPct,
          includeShippingInTax: true,
          includeServiceInTax: false,
        ),
      );
      expect(tf.taxableBase, 110000);
      expect(tf.taxAmount, 11000);
      expect(tf.grandTotal, 126000);

      // false, true -> taxableBase = 105.000 -> tax 10.500
      final ft = PricingCalculator.calculate(
        PricingInput(
          items: items,
          shippingFee: shipping,
          serviceFeePercent: servicePct,
          taxPercent: taxPct,
          includeShippingInTax: false,
          includeServiceInTax: true,
        ),
      );
      expect(ft.taxableBase, 105000);
      expect(ft.taxAmount, 10500);
      expect(ft.grandTotal, 125500);

      // true, true -> taxableBase = 115.000 -> tax 11.500
      final tt = PricingCalculator.calculate(
        PricingInput(
          items: items,
          shippingFee: shipping,
          serviceFeePercent: servicePct,
          taxPercent: taxPct,
          includeShippingInTax: true,
          includeServiceInTax: true,
        ),
      );
      expect(tt.taxableBase, 115000);
      expect(tt.taxAmount, 11500);
      expect(tt.grandTotal, 126500);

      // countTaxAsIncome: true -> netRevenue termasuk pajak
      final taxAsIncome = PricingCalculator.calculate(
        PricingInput(
          items: items,
          shippingFee: shipping,
          serviceFeePercent: servicePct,
          taxPercent: taxPct,
          includeShippingInTax: true,
          includeServiceInTax: true,
          countTaxAsIncome: true,
        ),
      );
      expect(taxAsIncome.netRevenue, 126500);
      expect(taxAsIncome.netProfit, 66500);
    });

    test('pajak inklusif tidak menambah grandTotal dan mengekstrak pajak', () {
      final items = [CartItem(product: itemA, qty: 5)]; // 100.000 + 10.000 = 110.000
      final result = PricingCalculator.calculate(
        PricingInput(
          items: items,
          shippingFee: 10000,
          taxPercent: 10,
          includeShippingInTax: true,
          includeServiceInTax: false,
          taxInclusive: true,
          countTaxAsIncome: false,
        ),
      );

      expect(result.grandTotal, 110000);
      expect(result.taxAmount, 10000);
      expect(result.netRevenue, 100000);
      expect(result.netProfit, 40000);

      final withTaxIncome = PricingCalculator.calculate(
        PricingInput(
          items: items,
          shippingFee: 10000,
          taxPercent: 10,
          includeShippingInTax: true,
          includeServiceInTax: false,
          taxInclusive: true,
          countTaxAsIncome: true,
        ),
      );
      expect(withTaxIncome.grandTotal, 110000);
      expect(withTaxIncome.netRevenue, 110000);
      expect(withTaxIncome.netProfit, 50000);
    });
  });

  test('transaksi dengan pricing eksklusif & inklusif bertahan saat restart',
      () async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    final repos = EcoRepositories(db);
    addTearDown(db.close);

    final state1 = EcoState(repositories: repos);
    addTearDown(state1.dispose);
    await state1.initialize();

    state1.addProduct(itemA);
    state1.addProduct(itemB);
    await state1.flushPendingWrites();

    // Transaksi 1: eksklusif
    state1.addToCart(itemA); // 20.000, modal 12.000
    state1.addToCart(itemB); // 10.000, modal 4.000
    final exclPricing = PricingCalculator.calculate(
      PricingInput(
        items: state1.cart,
        discount: const DiscountItem(id: 'd1', name: 'Diskon', value: 5000),
        shippingFee: 5000,
        serviceFeePercent: 10, // 10% dari 25.000 = 2.500
        taxPercent: 10, // 10% dari (25.000 + 2.500) = 2.750
        includeShippingInTax: false,
        includeServiceInTax: true,
        taxInclusive: false,
        countTaxAsIncome: false,
      ),
    );
    final trxExcl = state1.addTransaction(
      paid: exclPricing.grandTotal,
      method: 'Cash',
      note: 'Eksklusif',
      printNote: true,
      customer: 'Tidak ada',
      pricing: exclPricing,
    );

    // Transaksi 2: inklusif
    state1.addToCart(itemA); // 20.000, modal 12.000
    final inclPricing = PricingCalculator.calculate(
      PricingInput(
        items: state1.cart,
        shippingFee: 2000,
        taxPercent: 10,
        includeShippingInTax: true,
        includeServiceInTax: false,
        taxInclusive: true,
        countTaxAsIncome: false,
      ),
    );
    final trxIncl = state1.addTransaction(
      paid: inclPricing.grandTotal,
      method: 'QRIS',
      note: 'Inklusif',
      printNote: true,
      customer: 'Tidak ada',
      pricing: inclPricing,
    );

    await state1.flushPendingWrites();

    // Simulasi restart aplikasi.
    final state2 = EcoState(repositories: repos);
    addTearDown(state2.dispose);
    await state2.initialize();

    final loadedExcl = state2.transactionById(trxExcl.id)!;
    expect(loadedExcl.subtotal, 30000);
    expect(loadedExcl.discountAmount, 5000);
    expect(loadedExcl.shippingFee, 5000);
    expect(loadedExcl.serviceFee, 2500);
    expect(loadedExcl.taxAmount, 2750);
    expect(loadedExcl.taxInclusive, isFalse);
    expect(loadedExcl.total, 35250);
    expect(loadedExcl.cost, 16000);
    expect(loadedExcl.revenue, 32500);
    expect(loadedExcl.profit, 16500);

    final loadedIncl = state2.transactionById(trxIncl.id)!;
    expect(loadedIncl.subtotal, 20000);
    expect(loadedIncl.shippingFee, 2000);
    expect(loadedIncl.taxAmount, 2000);
    expect(loadedIncl.taxInclusive, isTrue);
    expect(loadedIncl.total, 22000);
    expect(loadedIncl.cost, 12000);
    expect(loadedIncl.revenue, 20000);
    expect(loadedIncl.profit, 8000);
  });

  testWidgets('checkout menerapkan diskon, pengiriman, layanan, pajak ke detail & laporan',
      (tester) async {
    tester.view.physicalSize = const Size(360, 704);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final state = EcoState();
    addTearDown(state.dispose);
    state.setSetting(() {
      state.shippingFee = 5000;
      state.serviceFeePercent = 10;
      state.taxPercent = 10;
      state.includeShippingInTax = false;
      state.includeServiceInTax = true;
      state.taxInclusive = false;
      state.countTaxAsIncome = false;
    });
    state.addProduct(itemA); // 20.000, modal 12.000
    state.addDiscount(
      const DiscountItem(id: 'disc-1', name: 'Promo Kopi', value: 5000),
    );

    await tester.pumpWidget(EcoApp(state: state, showSplash: false));
    await tester.pumpAndSettle();

    // Beranda -> Pesanan Baru -> Kopi Susu (20.000) -> Checkout
    await tester.tap(find.text('Pesanan Baru'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Kopi Susu'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Rp20.000').last);
    await tester.pumpAndSettle();

    // Terapkan diskon tersimpan 5.000 -> discounted 15.000
    await tester.tap(find.byIcon(Icons.local_offer_rounded));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Promo Kopi'));
    await tester.pumpAndSettle();
    expect(find.text('-Rp5.000'), findsOneWidget);
    expect(find.text('Rp15.000'), findsOneWidget);

    // Terapkan pengiriman 5.000 (pre-fill dari pengaturan)
    await tester.tap(find.byIcon(Icons.local_shipping_rounded));
    await tester.pumpAndSettle();
    await tester.tap(find.text('TERAPKAN'));
    await tester.pumpAndSettle();

    // Terapkan layanan 10% (1.500)
    await tester.tap(find.byIcon(Icons.volunteer_activism_rounded));
    await tester.pumpAndSettle();
    await tester.tap(find.text('TERAPKAN'));
    await tester.pumpAndSettle();

    // Terapkan pajak 10% dari (15.000 + 1.500) = 1.650
    await tester.tap(find.byIcon(Icons.account_balance_rounded));
    await tester.pumpAndSettle();
    await tester.tap(find.text('TERAPKAN'));
    await tester.pumpAndSettle();

    // Total Akhir = 15.000 + 5.000 + 1.500 + 1.650 = 23.150
    expect(find.text('Rp23.150'), findsOneWidget);

    // Bayar Lunas -> Detail Transaksi lewat tab Hari Ini
    await tester.tap(find.text('BAYAR LUNAS'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('SELESAI'));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('nav-today')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Rp23.150'));
    await tester.pumpAndSettle();

    // Detail Transaksi: harga modal 12.000, pendapatan 21.500, laba 9.500
    expect(find.text('-Rp5.000'), findsOneWidget);
    expect(find.text('Rp5.000'), findsOneWidget);
    expect(find.text('Rp1.500'), findsOneWidget);
    expect(find.text('Rp1.650'), findsOneWidget);
    expect(find.text('Rp12.000'), findsOneWidget);
    expect(find.text('Rp9.500'), findsOneWidget);

    // Laporan periode Hari Ini -> Laba bersih 9.500
    await tester.tap(find.byIcon(Icons.arrow_back_rounded));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('nav-report')));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.tune_rounded));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Hari Ini'));
    await tester.pumpAndSettle();

    expect(find.text('Rp21.500'), findsOneWidget);
    expect(find.text('Rp9.500'), findsOneWidget);
  });
}
