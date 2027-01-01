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

const _trackedProduct = Product(
  id: 'p-ledger',
  name: 'Produk Stok',
  sku: 'LED1',
  category: 'Makanan',
  price: 20000,
  costPrice: 10000,
  stock: 10,
  trackStock: true,
);

const _unlimitedProduct = Product(
  id: 'p-unlimited',
  name: 'Produk Tanpa Stok',
  sku: 'UNL1',
  category: 'Makanan',
  price: 5000,
  costPrice: 2000,
  stock: 0,
  trackStock: false,
);

void main() {
  setUpAll(_loadFonts);

  test('penjualan memotong stok lokal & SQLite serta mencatat SALE', () async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    final repos = EcoRepositories(db);
    addTearDown(db.close);

    final state = EcoState(repositories: repos);
    addTearDown(state.dispose);
    await state.initialize();

    state.addProduct(_trackedProduct);
    state.addProduct(_unlimitedProduct);
    await state.flushPendingWrites();

    state.addToCart(_trackedProduct);
    state.setCartQty(_trackedProduct.id, 3);
    state.addToCart(_unlimitedProduct);
    final trx = state.addTransaction(
      paid: 65000,
      method: 'Cash',
      note: 'Penjualan stok',
      printNote: true,
      customer: 'Tidak ada',
      createdAt: DateTime(2027, 1, 1, 10),
    );
    await state.flushPendingWrites();

    // Stok lokal langsung terpotong untuk produk trackStock.
    expect(
      state.products.firstWhere((p) => p.id == _trackedProduct.id).stock,
      7,
    );
    expect(
      state.products.firstWhere((p) => p.id == _unlimitedProduct.id).stock,
      0,
    );

    // SQLite + buku besar stok mencatat mutasi SALE.
    expect((await repos.products.getById(_trackedProduct.id))?.stock, 7);
    expect((await repos.products.getById(_unlimitedProduct.id))?.stock, 0);
    final movements =
        await repos.products.getStockMovements(_trackedProduct.id);
    expect(movements, hasLength(1));
    expect(movements.single.delta, -3);
    expect(movements.single.reason, 'SALE');
    expect(movements.single.refId, trx.id);
    expect(
      await repos.products.getStockMovements(_unlimitedProduct.id),
      isEmpty,
    );

    // Restart: stok hasil penjualan bertahan.
    final state2 = EcoState(repositories: repos);
    addTearDown(state2.dispose);
    await state2.initialize();
    expect(
      state2.products.firstWhere((p) => p.id == _trackedProduct.id).stock,
      7,
    );
  });

  test('pembatalan restock otomatis mengikuti toggle cancelFillsNote', () async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    final repos = EcoRepositories(db);
    addTearDown(db.close);

    final state = EcoState(repositories: repos);
    addTearDown(state.dispose);
    await state.initialize();
    state.addProduct(_trackedProduct);
    await state.flushPendingWrites();

    // Toggle default aktif -> batal mengembalikan stok.
    state.addToCart(_trackedProduct);
    state.setCartQty(_trackedProduct.id, 3);
    final trx = state.addTransaction(
      paid: 60000,
      method: 'Cash',
      note: '',
      printNote: true,
      customer: 'Tidak ada',
      createdAt: DateTime(2027, 1, 1, 11),
    );
    expect(trx.status, 'LUNAS');
    await state.flushPendingWrites();
    expect(
      state.products.firstWhere((p) => p.id == _trackedProduct.id).stock,
      7,
    );

    state.cancelTransaction(trx.id);
    await state.flushPendingWrites();
    expect(trx.isCancelled, isTrue);
    expect(
      state.products.firstWhere((p) => p.id == _trackedProduct.id).stock,
      10,
    );
    expect((await repos.products.getById(_trackedProduct.id))?.stock, 10);
    var movements =
        await repos.products.getStockMovements(_trackedProduct.id);
    expect(movements.map((m) => m.reason).toSet(), {'SALE', 'CANCEL_RESTOCK'});
    expect(
      movements.firstWhere((m) => m.reason == 'CANCEL_RESTOCK').delta,
      3,
    );

    // Pembatalan kedua idempoten: stok & ledger tidak berubah lagi.
    state.cancelTransaction(trx.id);
    await state.flushPendingWrites();
    expect(
      state.products.firstWhere((p) => p.id == _trackedProduct.id).stock,
      10,
    );
    expect(
      await repos.products.getStockMovements(_trackedProduct.id),
      hasLength(2),
    );

    // Toggle dimatikan -> batal tidak mengembalikan stok maupun mencatat ledger.
    state.setSetting(() => state.cancelFillsNote = false);
    state.addToCart(_trackedProduct);
    state.setCartQty(_trackedProduct.id, 2);
    final trx2 = state.addTransaction(
      paid: 40000,
      method: 'Cash',
      note: '',
      printNote: true,
      customer: 'Tidak ada',
      createdAt: DateTime(2027, 1, 1, 12),
    );
    await state.flushPendingWrites();
    expect(
      state.products.firstWhere((p) => p.id == _trackedProduct.id).stock,
      8,
    );
    state.cancelTransaction(trx2.id);
    await state.flushPendingWrites();
    expect(trx2.isCancelled, isTrue);
    expect(
      state.products.firstWhere((p) => p.id == _trackedProduct.id).stock,
      8,
    );
    expect((await repos.products.getById(_trackedProduct.id))?.stock, 8);
    movements = await repos.products.getStockMovements(_trackedProduct.id);
    expect(movements, hasLength(3));
    expect(movements.where((m) => m.reason == 'SALE'), hasLength(2));
    expect(
      movements.where((m) => m.reason == 'CANCEL_RESTOCK'),
      hasLength(1),
    );
    expect((await repos.products.getStockMovements(_trackedProduct.id))
        .where((m) => m.refId == trx2.id && m.reason == 'CANCEL_RESTOCK'),
        isEmpty);

    // Toggle tersimpan saat restart.
    final state2 = EcoState(repositories: repos);
    addTearDown(state2.dispose);
    await state2.initialize();
    expect(state2.cancelFillsNote, isFalse);
  });

  test('penyesuaian stok manual mencatat MANUAL_ADJUST', () async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    final repos = EcoRepositories(db);
    addTearDown(db.close);

    final state = EcoState(repositories: repos);
    addTearDown(state.dispose);
    await state.initialize();
    state.addProduct(_trackedProduct);
    await state.flushPendingWrites();

    state.updateProductStock(_trackedProduct.id, 16);
    await state.flushPendingWrites();
    expect(
      state.products.firstWhere((p) => p.id == _trackedProduct.id).stock,
      16,
    );
    expect((await repos.products.getById(_trackedProduct.id))?.stock, 16);

    var movements =
        await repos.products.getStockMovements(_trackedProduct.id);
    expect(movements, hasLength(1));
    expect(movements.single.delta, 6);
    expect(movements.single.reason, 'MANUAL_ADJUST');
    expect(movements.single.note, contains('Mode Stok'));

    state.updateProductStock(_trackedProduct.id, 4);
    await state.flushPendingWrites();
    state.updateProductStock(_trackedProduct.id, 4);
    await state.flushPendingWrites();

    movements = await repos.products.getStockMovements(_trackedProduct.id);
    expect(movements, hasLength(2));
    expect(movements.where((m) => m.delta == -12), hasLength(1));
    expect(movements.where((m) => m.reason == 'MANUAL_ADJUST'), hasLength(2));
    expect((await repos.products.getById(_trackedProduct.id))?.stock, 4);

    final state2 = EcoState(repositories: repos);
    addTearDown(state2.dispose);
    await state2.initialize();
    expect(
      state2.products.firstWhere((p) => p.id == _trackedProduct.id).stock,
      4,
    );
  });

  testWidgets('ubah stok dari Mode Stok tersimpan sebagai penyesuaian manual',
      (tester) async {
    tester.view.physicalSize = const Size(360, 704);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final state = EcoState();
    addTearDown(state.dispose);
    state.addProduct(_trackedProduct);

    await tester.pumpWidget(EcoApp(state: state, showSplash: false));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('nav-products')));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.unarchive_rounded));
    await tester.pumpAndSettle();
    expect(find.text('Produk - Mode Stok'), findsOneWidget);
    expect(find.text('Produk Stok'), findsOneWidget);

    await tester.tap(find.text('Produk Stok'));
    await tester.pumpAndSettle();
    expect(find.text('Ubah Stok'), findsOneWidget);
    await tester.enterText(find.byType(TextField).last, '20');
    await tester.tap(find.text('Simpan'));
    await tester.pumpAndSettle();

    expect(find.textContaining('diubah menjadi 20'), findsOneWidget);
    expect(find.text('20 pcs'), findsOneWidget);
    expect(
      state.products.firstWhere((p) => p.id == 'p-ledger').stock,
      20,
    );
  });
}
