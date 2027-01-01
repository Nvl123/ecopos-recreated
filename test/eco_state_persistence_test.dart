import 'package:drift/native.dart';
import 'package:eco_pos/data/local/app_database.dart';
import 'package:eco_pos/data/repositories/repositories.dart';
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

  test('EcoState menyimpan seluruh mutasi ke SQLite dan bertahan saat restart',
      () async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    final repos = EcoRepositories(db);
    addTearDown(db.close);

    final state1 = EcoState(repositories: repos);
    addTearDown(state1.dispose);
    await state1.initialize();

    expect(state1.productCount, 10);
    expect(state1.categoryItems.length, 18);
    expect(state1.units.length, 11);
    expect(
      state1.paymentMethods,
      ['Cash', 'Kartu Debit', 'QRIS', 'Transfer Bank'],
    );
    expect(state1.products.first.id, 'p1');

    // Kategori: add, update, reorder, remove
    state1.addCategory('Snack Baru', const Color(0xFF123456));
    final addedCat = state1.categoryItems.last;
    state1.updateCategory(addedCat.id, 'Camilan', const Color(0xFF654321));
    state1.reorderCategories(state1.categoryItems.length - 1, 0);
    state1.removeCategory('c1');

    // Produk: add, update, updateProductStock, delete
    const newProduct = Product(
      id: 'p-new',
      name: 'Kopi Sachet',
      sku: 'KP99',
      category: 'Camilan',
      price: 2500,
      unit: 'pcs',
      stock: 15,
      trackStock: true,
    );
    state1.addProduct(newProduct);
    state1.updateProduct(newProduct.copyWith(price: 3000));
    state1.updateProductStock('p-new', 22);
    state1.deleteProduct('p2');

    // Satuan
    state1.addUnit('pak', isFraction: false);
    state1.addUnit('liter', isFraction: true);
    state1.addUnit('PAK', isFraction: true); // duplikat diabaikan

    // Metode pembayaran (Cash terlindungi)
    state1.addPaymentMethod('OVO');
    state1.addPaymentMethod('GoPay');
    state1.removePaymentMethod('Cash');
    state1.removePaymentMethod('GoPay');

    // Pelanggan
    const customer = Customer(
      id: 'cu-1',
      name: 'Ibu Sari',
      phone: '08123456789',
      address: 'Jl. Melati 5',
    );
    state1.addCustomer(customer);
    state1.updateCustomer(customer.copyWith(phone: '08129999999'));

    // Diskon
    state1.addDiscount(
      const DiscountItem(
        id: 'disc-1',
        name: 'Diskon Lebaran',
        promoCode: 'LEBARAN',
        isPercent: true,
        value: 15,
        restrictToProducts: true,
        productIds: ['p-new'],
      ),
    );

    // Transaksi: add, updateNote, cancel
    state1.addToCart(state1.products.first);
    final trx = state1.addTransaction(
      paid: 5000,
      method: 'OVO',
      note: 'Catatan awal',
      printNote: true,
      customer: 'Ibu Sari',
      manualInvoice: 'IN/PERSIST/001',
    );
    state1.updateTransactionNote(trx.id, 'Catatan diperbarui');
    state1.cancelTransaction(trx.id);

    // Pengaturan
    state1.setSetting(() {
      state1.currency = 'USD';
      state1.taxPercent = 11;
      state1.sortOrder = 'Nama A-Z';
      state1.receiptStoreName = 'Toko Berkah';
      state1.autoBackup = false;
    });

    await state1.flushPendingWrites();

    // Simulasi restart aplikasi: EcoState baru di atas database yang sama.
    final state2 = EcoState(repositories: repos);
    addTearDown(state2.dispose);
    await state2.initialize();

    expect(state2.categoryItems.first.name, 'Camilan');
    expect(state2.categoryItems.first.color, const Color(0xFF654321));
    expect(state2.categoryItems.any((c) => c.id == 'c1'), isFalse);

    expect(state2.productCount, 10); // 10 - 1 deleted + 1 added
    final loadedNew = state2.products.firstWhere((p) => p.id == 'p-new');
    expect(loadedNew.name, 'Kopi Sachet');
    expect(loadedNew.category, 'Camilan');
    expect(loadedNew.price, 3000);
    expect(loadedNew.stock, 22);
    expect(state2.products.any((p) => p.id == 'p2'), isFalse);

    expect(state2.availableUnits, containsAll(['pak', 'liter']));
    expect(
      state2.units.where((u) => u.name.toLowerCase() == 'pak').length,
      1,
    );
    expect(
      state2.units.firstWhere((u) => u.name == 'liter').isFraction,
      isTrue,
    );

    expect(state2.paymentMethods, containsAll(['Cash', 'OVO']));
    expect(state2.paymentMethods.contains('GoPay'), isFalse);

    expect(state2.customers.single.name, 'Ibu Sari');
    expect(state2.customers.single.phone, '08129999999');

    expect(state2.discounts.single.name, 'Diskon Lebaran');
    expect(state2.discounts.single.productIds, ['p-new']);

    final loadedTrx = state2.transactionById(trx.id);
    expect(loadedTrx, isNotNull);
    expect(loadedTrx!.invoice, 'IN/PERSIST/001');
    expect(loadedTrx.note, 'Catatan diperbarui');
    expect(loadedTrx.status, 'DIBATALKAN');
    expect(loadedTrx.method, 'OVO');

    expect(state2.currency, 'USD');
    expect(state2.taxPercent, 11);
    expect(state2.sortOrder, 'Nama A-Z');
    expect(state2.receiptStoreName, 'Toko Berkah');
    expect(state2.autoBackup, isFalse);
  });

  testWidgets('Produk (N) dinamis terhubung dengan SQLite', (tester) async {
    tester.view.physicalSize = const Size(360, 704);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    late AppDatabase db;
    late EcoRepositories repos;
    late EcoState state;

    await tester.runAsync(() async {
      db = AppDatabase.forTesting(NativeDatabase.memory());
      repos = EcoRepositories(db);
      state = EcoState(repositories: repos);
      await state.initialize();
    });

    await tester.pumpWidget(EcoApp(state: state, showSplash: false));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('nav-products')));
    await tester.pumpAndSettle();
    expect(find.text('Produk (10)'), findsOneWidget);

    await tester.runAsync(() async {
      state.addProduct(
        const Product(
          id: 'p-widget-11',
          name: 'Produk Baru Dinamis',
          sku: 'DN11',
          category: 'Tanpa Kategori',
          price: 12000,
        ),
      );
      await state.flushPendingWrites();
      expect(await repos.products.count(), 11);
    });
    await tester.pumpAndSettle();
    expect(find.text('Produk (11)'), findsOneWidget);
    expect(find.text('Produk Baru Dinamis'), findsOneWidget);

    await tester.runAsync(() async {
      await db.close();
    });
    state.dispose();
  });

  test('Keranjang aktif dan draft transaksi bertahan saat restart', () async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    final repos = EcoRepositories(db);
    addTearDown(db.close);

    final state1 = EcoState(repositories: repos);
    addTearDown(state1.dispose);
    await state1.initialize();

    final p1 = state1.products.first; // 73.000
    final p2 = state1.products[1]; // 27.000
    state1.addToCart(p1);
    state1.addToCart(p2);
    state1.setCartQty(p1.id, 2);
    await state1.flushPendingWrites();

    // Restart 1: keranjang aktif bertahan.
    final state2 = EcoState(repositories: repos);
    addTearDown(state2.dispose);
    await state2.initialize();

    expect(state2.cartCount, 3);
    expect(state2.cartTotal, 173000);
    expect(state2.draftCarts, isEmpty);

    // Simpan sebagai draft.
    final draft = state2.saveCartAsDraft(
      label: 'Meja 2',
      note: 'Tanpa es',
      customer: 'Ibu Sari',
    );
    expect(draft, isNotNull);
    await state2.flushPendingWrites();

    // Restart 2: keranjang kosong & draft tersimpan utuh.
    final state3 = EcoState(repositories: repos);
    addTearDown(state3.dispose);
    await state3.initialize();

    expect(state3.hasCartItems, isFalse);
    expect(state3.draftCarts.length, 1);
    expect(state3.draftCarts.single.label, 'Meja 2');
    expect(state3.draftCarts.single.note, 'Tanpa es');
    expect(state3.draftCarts.single.customerName, 'Ibu Sari');
    expect(state3.draftCarts.single.total, 173000);
    expect(state3.draftCarts.single.itemCount, 3);

    // Pulihkan draft ke keranjang aktif.
    expect(state3.loadDraftToCart(draft!.id), isTrue);
    await state3.flushPendingWrites();

    // Restart 3: draft terhapus & keranjang aktif memulihkan item + metadata.
    final state4 = EcoState(repositories: repos);
    addTearDown(state4.dispose);
    await state4.initialize();

    expect(state4.draftCarts, isEmpty);
    expect(state4.cartCount, 3);
    expect(state4.cartTotal, 173000);
    expect(state4.cartNote, 'Tanpa es');
    expect(state4.cartCustomer, 'Ibu Sari');

    // Selesaikan transaksi -> keranjang aktif ikut bersih di SQLite.
    state4.addTransaction(
      paid: 200000,
      method: 'Cash',
      note: state4.cartNote,
      printNote: true,
      customer: state4.cartCustomer,
    );
    await state4.flushPendingWrites();
    expect(await repos.carts.getCurrentCart(), isNull);

    // Simpan draft kedua lalu hapus -> pastikan ikut terhapus di SQLite.
    state4.addToCart(state4.products.first);
    final draft2 = state4.saveCartAsDraft(label: 'Hapus Saya');
    expect(draft2, isNotNull);
    await state4.flushPendingWrites();
    expect((await repos.carts.getAll(isDraft: true)).length, 1);

    state4.deleteDraftCart(draft2!.id);
    await state4.flushPendingWrites();
    expect(await repos.carts.getAll(), isEmpty);
  });

  testWidgets('Alur UI simpan, lanjutkan, dan hapus draft transaksi', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 704);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final state = EcoState();
    addTearDown(state.dispose);

    await tester.pumpWidget(EcoApp(state: state, showSplash: false));
    await tester.pumpAndSettle();
    expect(find.text('Tidak ada keranjang yang aktif'), findsOneWidget);

    // Buka Pesanan Baru -> tambah 2x produk -> simpan draft.
    await tester.tap(find.text('Pesanan Baru'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('1 Ds ABC Botol 200').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('1 Ds ABC Botol 200').first);
    await tester.pumpAndSettle();
    expect(find.text('Rp146.000'), findsWidgets);

    await tester.tap(find.byIcon(Icons.save_rounded));
    await tester.pumpAndSettle();

    // Kembali ke Beranda: kartu Draft #1 tampil.
    expect(find.text('Pesanan Baru'), findsOneWidget);
    expect(find.text('Tidak ada keranjang yang aktif'), findsNothing);
    expect(find.text('Draft #1'), findsOneWidget);
    expect(find.text('Total Rp146.000'), findsOneWidget);

    // Tap kartu draft -> terbuka Tambah Transaksi dengan total terpulihkan.
    await tester.tap(find.text('Draft #1'));
    await tester.pumpAndSettle();
    expect(find.text('Tambah Transaksi'), findsOneWidget);
    expect(find.text('Rp146.000'), findsWidgets);

    // Lanjut ke Checkout -> isi catatan -> simpan draft dari AppBar.
    await tester.tap(find.byKey(const ValueKey('cart-checkout-btn')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('RINCIAN'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'Bungkus terpisah');
    await tester.tap(find.byIcon(Icons.save_rounded));
    await tester.pumpAndSettle();

    expect(find.text('Draft #1'), findsOneWidget);
    expect(find.textContaining('Bungkus terpisah'), findsOneWidget);

    // Hapus draft dari Beranda -> kembali ke placeholder kosong.
    await tester.tap(find.byIcon(Icons.delete_outline_rounded));
    await tester.pumpAndSettle();
    expect(find.text('Tidak ada keranjang yang aktif'), findsOneWidget);
    expect(state.draftCarts, isEmpty);
  });
}
