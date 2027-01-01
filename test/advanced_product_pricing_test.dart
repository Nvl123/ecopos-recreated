import 'package:drift/native.dart';
import 'package:eco_pos/data/local/app_database.dart';
import 'package:eco_pos/data/repositories/repositories.dart';
import 'package:eco_pos/domain/pricing_calculator.dart';
import 'package:eco_pos/main.dart';
import 'package:eco_pos/models.dart';
import 'package:eco_pos/state.dart';
import 'package:eco_pos/utils/format.dart';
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

  group('Format & parser desimal/pecahan', () {
    test('formatNumber, formatRupiah, formatDecimalRupiah', () {
      expect(formatNumber(73000), '73.000');
      expect(formatNumber(73000, useDecimal: true), '73.000,00');
      expect(formatRupiah(73000), 'Rp73.000');
      expect(formatRupiah(73000, useDecimal: true), 'Rp73.000,00');
      expect(formatRupiah(-25000, useDecimal: true), '-Rp25.000,00');
      expect(formatDecimalRupiah(3932.5, useDecimal: true), 'Rp3.932,50');
    });

    test('formatQty dan parseFlexibleDouble', () {
      expect(formatQty(2.0), '2');
      expect(formatQty(1.5), '1.5');
      expect(formatQty(0.25), '0.25');
      expect(parseFlexibleDouble('1,5'), 1.5);
      expect(parseFlexibleDouble('2.75'), 2.75);
      expect(parseFlexibleDouble('10'), 10.0);
    });
  });

  group('Varian & harga grosir', () {
    const varSmall = ProductVariant(
      id: 'v-s',
      name: 'Kecil',
      price: 10000,
      costPrice: 6000,
      stock: 5,
      trackStock: true,
    );
    const varLarge = ProductVariant(
      id: 'v-l',
      name: 'Besar',
      price: 20000,
      costPrice: 12000,
      stock: 5,
      trackStock: true,
    );
    const product = Product(
      id: 'p-adv',
      name: 'Kopi Bubuk',
      sku: 'KB1',
      category: 'Minuman',
      price: 15000,
      costPrice: 8000,
      unit: 'kg',
      stock: 10,
      trackStock: true,
      hasVariants: true,
      wholesaleEnabled: true,
      variants: [varSmall, varLarge],
      wholesales: [
        ProductWholesale(id: 'w1', minimumQty: 2.5, price: 13000),
        ProductWholesale(id: 'w2', minimumQty: 5, price: 11000),
        ProductWholesale(
          id: 'w3',
          minimumQty: 3,
          price: 17000,
          variantId: 'v-l',
        ),
      ],
    );

    test('effectiveUnitPrice memilih tier grosir & prioritas varian', () {
      expect(product.effectiveUnitPrice(qty: 1), 15000);
      expect(product.effectiveUnitPrice(qty: 2.5), 13000);
      expect(product.effectiveUnitPrice(qty: 6), 11000);
      expect(product.effectiveUnitPrice(qty: 2, variant: varLarge), 20000);
      expect(product.effectiveUnitPrice(qty: 3, variant: varLarge), 17000);
      expect(product.priceRangeLabel(), 'Rp10.000 - Rp20.000');
    });

    test('PricingCalculator mendukung qty pecahan, varian, dan grosir', () {
      final result = PricingCalculator.calculate(
        PricingInput(
          items: [
            CartItem(
              product: product.copyWith(hasVariants: false, variants: const []),
              qty: 1.5, // 1.5 * 15.000 = 22.500, modal 12.000
            ),
            CartItem(
              product: product,
              variant: varLarge,
              qty: 3, // grosir 17.000 * 3 = 51.000, modal 36.000
            ),
          ],
        ),
      );
      expect(result.subtotal, 73500);
      expect(result.totalCost, 48000);
      expect(result.netProfit, 25500);
    });
  });

  test(
    'produk varian, grosir, keranjang pecahan, dan stok varian bertahan di SQLite',
    () async {
      final db = AppDatabase.forTesting(NativeDatabase.memory());
      final repos = EcoRepositories(db);
      addTearDown(db.close);

      final state1 = EcoState(repositories: repos);
      addTearDown(state1.dispose);
      await state1.initialize();

      const sugar = Product(
        id: 'p-sugar',
        name: 'Gula Pasir',
        sku: 'GL1',
        category: 'Tanpa Kategori',
        price: 16000,
        costPrice: 12000,
        unit: 'kg',
        stock: 10,
        trackStock: true,
        wholesaleEnabled: true,
        wholesales: [
          ProductWholesale(id: 'ws-g1', minimumQty: 5, price: 14500),
        ],
      );
      const shirtVarM = ProductVariant(
        id: 'v-m',
        name: 'Ukuran M',
        sku: 'KAOS-M',
        price: 50000,
        costPrice: 30000,
        stock: 5,
        trackStock: true,
      );
      const shirt = Product(
        id: 'p-shirt',
        name: 'Kaos Polos',
        sku: 'KAOS',
        category: 'Tanpa Kategori',
        price: 50000,
        hasVariants: true,
        wholesaleEnabled: true,
        variants: [shirtVarM],
        wholesales: [
          ProductWholesale(
            id: 'ws-s1',
            minimumQty: 3,
            price: 45000,
            variantId: 'v-m',
          ),
        ],
      );

      state1.addProduct(sugar);
      state1.addProduct(shirt);
      state1.addToCart(sugar, qty: 1.5);
      state1.addToCart(shirt, variant: shirtVarM, qty: 3);
      await state1.flushPendingWrites();

      // Restart 1: cek hidrasi varian, grosir, dan keranjang pecahan.
      final state2 = EcoState(repositories: repos);
      addTearDown(state2.dispose);
      await state2.initialize();

      final loadedSugar =
          state2.products.firstWhere((p) => p.id == 'p-sugar');
      final loadedShirt =
          state2.products.firstWhere((p) => p.id == 'p-shirt');
      expect(loadedSugar.stock, 10.0);
      expect(loadedSugar.wholesales.single.minimumQty, 5.0);
      expect(loadedShirt.variants.single.name, 'Ukuran M');
      expect(loadedShirt.variants.single.stock, 5.0);
      expect(state2.cartCount, 4.5);
      expect(state2.cartTotal, 24000 + 135000); // 1.5*16k + 3*45k (grosir)

      // Checkout -> stok pecahan 10 -> 8.5, stok varian 5 -> 2.
      final trx = state2.addTransaction(
        paid: state2.cartTotal,
        method: 'Cash',
        note: '',
        printNote: true,
        customer: 'Tidak ada',
      );
      await state2.flushPendingWrites();

      expect(
        state2.products.firstWhere((p) => p.id == 'p-sugar').stock,
        8.5,
      );
      expect(
        state2.products
            .firstWhere((p) => p.id == 'p-shirt')
            .variants
            .single
            .stock,
        2.0,
      );
      expect((await repos.products.getById('p-sugar'))?.stock, 8.5);
      expect(
        (await repos.products.getById('p-shirt'))?.variants.single.stock,
        2.0,
      );
      final shirtMovements = await repos.products.getStockMovements('p-shirt');
      expect(shirtMovements.single.variantId, 'v-m');
      expect(shirtMovements.single.delta, -3.0);

      // Batal -> restock mengembalikan stok pecahan & varian secara akurat.
      state2.cancelTransaction(trx.id);
      await state2.flushPendingWrites();
      expect((await repos.products.getById('p-sugar'))?.stock, 10.0);
      expect(
        (await repos.products.getById('p-shirt'))?.variants.single.stock,
        5.0,
      );
    },
  );

  testWidgets('UI useDecimal, varian, grosir, dan qty pecahan bekerja',
      (tester) async {
    tester.view.physicalSize = const Size(360, 704);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final state = EcoState();
    addTearDown(state.dispose);
    state.setSetting(() => state.useDecimal = true);
    state.addProduct(
      const Product(
        id: 'p-beras',
        name: 'Beras Pandan',
        sku: 'BRS1',
        category: 'Tanpa Kategori',
        price: 14000,
        unit: 'kg',
        wholesaleEnabled: true,
        wholesales: [
          ProductWholesale(id: 'ws-b1', minimumQty: 5, price: 12000),
        ],
      ),
    );

    await tester.pumpWidget(EcoApp(state: state, showSplash: false));
    await tester.pumpAndSettle();

    // Produk tab menampilkan desimal Rp73.000,00.
    await tester.tap(find.byKey(const ValueKey('nav-products')));
    await tester.pumpAndSettle();
    expect(find.text('Rp73.000,00'), findsOneWidget);

    // Tambah varian via EditProductScreen.
    await tester.tap(find.text('1 Ds ABC Botol 200'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Aktifkan produk varian'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tambah Varian'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('variant-name-field')),
      'Pack 6',
    );
    await tester.enterText(
      find.byKey(const ValueKey('variant-price-field')),
      '20000',
    );
    await tester.tap(find.text('Simpan'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('LANJUT'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('LANJUT'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('SIMPAN'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();

    // Kembali ke Beranda -> Pesanan Baru -> beli Beras 1.5 kg.
    await tester.tap(find.byKey(const ValueKey('nav-home')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pesanan Baru'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Beras Pandan'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('1.5 kg'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('TAMBAHKAN'));
    await tester.pumpAndSettle();
    expect(find.text('Rp21.000,00'), findsWidgets);

    // Lanjut ke Checkout -> pastikan tampil 1.5 kg.
    await tester.tap(find.byKey(const ValueKey('cart-checkout-btn')));
    await tester.pumpAndSettle();
    expect(find.text('1.5 kg'), findsOneWidget);
  });
}
