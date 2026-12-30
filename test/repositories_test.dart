import 'package:drift/native.dart';
import 'package:eco_pos/data/local/app_database.dart';
import 'package:eco_pos/data/repositories/repositories.dart';
import 'package:eco_pos/models.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AppDatabase db;
  late EcoRepositories repos;

  setUp(() {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    repos = EcoRepositories(db);
  });

  tearDown(() async {
    await db.close();
  });

  test('CategoryRepository CRUD, reorder, dan softDelete', () async {
    await repos.categories.upsert(
      const CategoryItem(id: 'c1', name: 'Minuman', color: Color(0xFF556CE8)),
      sortOrder: 0,
    );
    await repos.categories.upsert(
      const CategoryItem(id: 'c2', name: 'Rokok', color: Color(0xFFE28B3C)),
      sortOrder: 1,
    );

    final found = await repos.categories.findByName('rokok');
    expect(found?.id, 'c2');

    await repos.categories.reorder(['c2', 'c1']);
    final ordered = await repos.categories.getAll();
    expect(ordered.map((e) => e.id).toList(), ['c2', 'c1']);

    await repos.categories.softDelete('c2');
    final afterDelete = await repos.categories.getAll();
    expect(afterDelete.map((e) => e.id).toList(), ['c1']);

    final outbox = await db.select(db.syncOutbox).get();
    expect(outbox.length, 5); // 2 upserts + 2 reorders + 1 delete
  });

  test('UnitRepository dan PaymentMethodRepository (Cash terlindungi)', () async {
    await repos.units.upsert(
      const UnitItem(id: 'u1', name: 'pcs', isFraction: false),
    );
    await repos.units.upsert(
      const UnitItem(id: 'u2', name: 'kg', isFraction: true),
    );
    expect((await repos.units.findByName('KG'))?.isFraction, isTrue);
    await repos.units.softDelete('u2');
    expect((await repos.units.getAll()).length, 1);

    await repos.paymentMethods.upsert(
      const PaymentMethodItem(id: 'pm-cash', name: 'Cash', isDefault: true),
    );
    await repos.paymentMethods.upsert(
      const PaymentMethodItem(id: 'pm-qris', name: 'QRIS'),
    );

    expect(await repos.paymentMethods.softDelete('pm-cash'), isFalse);
    expect(await repos.paymentMethods.softDelete('pm-qris'), isTrue);
    final remaining = await repos.paymentMethods.getAll();
    expect(remaining.map((e) => e.name).toList(), ['Cash']);
  });

  test('ProductRepository CRUD, opsi, stok ledger, dan filter', () async {
    await repos.products.upsert(
      const Product(
        id: 'p1',
        name: 'Kopi Susu',
        sku: 'KP01',
        barcode: '899123456',
        category: 'Minuman',
        price: 15000,
        costPrice: 8000,
        stock: 10,
        warningLimit: 3,
        unit: 'cup',
        trackStock: true,
        options: [
          ProductOption(
            id: 'opt-1',
            title: 'Extra',
            name: 'Shot Espresso',
            extraPrice: 4000,
            costPrice: 1500,
          ),
        ],
      ),
    );

    final loaded = await repos.products.getById('p1');
    expect(loaded, isNotNull);
    expect(loaded!.category, 'Minuman');
    expect(loaded.warningLimit, 3);
    expect(loaded.trackStock, isTrue);
    expect(loaded.options.single.title, 'Extra');
    expect(loaded.options.single.costPrice, 1500);

    // Kategori & satuan baru otomatis terbuat.
    expect(await repos.categories.findByName('Minuman'), isNotNull);
    expect(await repos.units.findByName('cup'), isNotNull);

    expect((await repos.products.findByBarcode('899123456'))?.id, 'p1');
    expect((await repos.products.findBySku('KP01'))?.id, 'p1');

    await repos.products.adjustStock(
      productId: 'p1',
      delta: -2,
      reason: 'SALE',
    );
    await repos.products.setStock(productId: 'p1', newStock: 5);
    expect((await repos.products.getById('p1'))?.stock, 5);
    final movements = await repos.products.getStockMovements('p1');
    expect(movements.length, 2);
    expect(movements.map((m) => m.delta).toSet(), {-2.0, -3.0});

    expect(await repos.products.count(stockModeOnly: true), 1);
    await repos.products.softDelete('p1');
    expect(await repos.products.count(), 0);
  });

  test('ProductRepository upsertBatch 5.200 produk idempoten', () async {
    final batch = List.generate(
      5200,
      (i) => Product(
        id: '',
        name: i == 0 ? 'Produk "Spesial" 0' : 'Barang Toko $i',
        sku: i % 6 == 0 ? '' : 'ID${i.toString().padLeft(4, '0')}',
        category: i % 10 == 0 ? 'rokok' : 'Tanpa Kategori',
        price: 1000 + i,
        unit: i % 500 == 0 ? 'dus' : 'pcs',
      ),
    );

    final inserted = await repos.products.upsertBatch(
      batch,
      autoCreateCategoriesAndUnits: true,
      recordOutbox: false,
    );
    expect(inserted, 5200);
    expect(await repos.products.count(), 5200);
    expect(await repos.categories.findByName('rokok'), isNotNull);
    expect(await repos.units.findByName('dus'), isNotNull);

    // Re-upsert should update without creating duplicates.
    final updated = await repos.products.upsertBatch(
      [
        const Product(
          id: '',
          name: 'Barang Toko 1 Diubah',
          sku: 'ID0001',
          category: 'rokok',
          price: 9999,
          unit: 'pcs',
        ),
        const Product(
          id: '',
          name: 'Produk "Spesial" 0',
          sku: '',
          category: 'Tanpa Kategori',
          price: 5555,
          unit: 'pcs',
        ),
      ],
      recordOutbox: true,
    );
    expect(updated, 2);
    expect(await repos.products.count(), 5200);
    expect((await repos.products.findBySku('ID0001'))?.price, 9999);
    final byName = await repos.products.getAll(query: 'Spesial');
    expect(byName.single.price, 5555);
  });

  test('CustomerRepository & DiscountRepository CRUD', () async {
    await repos.customers.upsertBatch([
      const Customer(id: 'cu1', name: 'Ibu Sari', phone: '08123', barcode: 'C01'),
      const Customer(id: 'cu2', name: 'Pak Budi', phone: '08999'),
    ]);
    expect((await repos.customers.getAll(query: '08123')).single.id, 'cu1');
    expect((await repos.customers.findByBarcode('C01'))?.name, 'Ibu Sari');
    await repos.customers.softDelete('cu2');
    expect((await repos.customers.getAll()).length, 1);

    await repos.products.upsert(
      const Product(
        id: 'px1',
        name: 'Produk Diskon',
        sku: 'PD1',
        category: 'Tanpa Kategori',
        price: 10000,
      ),
    );
    await repos.discounts.upsert(
      const DiscountItem(
        id: 'd1',
        name: 'Promo Akhir Tahun',
        promoCode: 'HEMAT10',
        isPercent: true,
        value: 10,
        restrictToProducts: true,
        productIds: ['px1'],
      ),
    );
    final loaded = await repos.discounts.getById('d1');
    expect(loaded?.productIds, ['px1']);
    await repos.discounts.softDelete('d1');
    expect((await repos.discounts.getAll()), isEmpty);
  });

  test('TransactionRepository create, cancel restock, cicilan, note', () async {
    const prod = Product(
      id: 'pt1',
      name: 'Teh Botol',
      sku: 'TB1',
      category: 'Minuman',
      price: 5000,
      costPrice: 3000,
      stock: 10,
      trackStock: true,
    );
    await repos.products.upsert(prod, recordOutbox: false);

    final trxDate = DateTime(2026, 12, 30, 10, 30);
    final trx = TransactionRecord(
      id: 'trx-1',
      invoice: 'IN/20261230/001',
      items: [CartItem(product: prod, qty: 3)],
      paid: 5000, // DP 5.000 dari 15.000 -> BELUM LUNAS
      method: 'Cash',
      createdAt: trxDate,
    );
    await repos.transactions.create(trx, adjustStock: true);

    expect((await repos.products.getById('pt1'))?.stock, 7);
    final afterCreate = await repos.transactions.getById('trx-1');
    expect(afterCreate?.status, 'BELUM LUNAS');
    expect(afterCreate?.paid, 5000);

    // Tambah pelunasan 10.000 -> LUNAS
    await repos.transactions.addPayment(
      transactionId: 'trx-1',
      amount: 10000,
      method: 'QRIS',
      note: 'Pelunasan',
    );
    final afterPay = await repos.transactions.getById('trx-1');
    expect(afterPay?.status, 'LUNAS');
    expect(afterPay?.paid, 15000);
    expect((await repos.transactions.getPayments('trx-1')).length, 2);

    await repos.transactions.updateNote('trx-1', 'Diambil sore');
    expect((await repos.transactions.getById('trx-1'))?.note, 'Diambil sore');

    // Batalkan + restock -> stok kembali ke 10
    await repos.transactions.cancel('trx-1', restock: true);
    expect((await repos.products.getById('pt1'))?.stock, 10);
    expect((await repos.transactions.getById('trx-1'))?.status, 'DIBATALKAN');

    // Filter includeCancelled: false
    final visible = await repos.transactions.getAll(
      from: trxDate,
      to: trxDate,
      includeCancelled: false,
    );
    expect(visible, isEmpty);
  });

  test('SettingsRepository & CartRepository', () async {
    await repos.settings.setValues({
      'currency': 'IDR',
      'useDecimal': true,
      'taxPercent': 11,
    });
    expect(await repos.settings.getString('currency'), 'IDR');
    expect(await repos.settings.getBool('useDecimal'), isTrue);
    expect(await repos.settings.getInt('taxPercent'), 11);

    final outboxBefore = await db.select(db.syncOutbox).get();
    expect(outboxBefore.length, 3);

    await repos.settings.setValue('theme', 'Gelap', recordOutbox: false);
    final outboxAfter = await db.select(db.syncOutbox).get();
    expect(outboxAfter.length, 3);

    final now = DateTime.now();
    await repos.carts.saveCart(
      ActiveCartRecord(
        id: CartRepository.currentCartId,
        items: [
          CartItem(
            product: const Product(
              id: 'p1',
              name: 'Indomie',
              sku: 'ID1',
              category: 'mie',
              price: 3500,
            ),
            qty: 2,
          ),
        ],
        note: 'Pedas',
        updatedAt: now,
      ),
    );
    final loadedCart = await repos.carts.getCurrentCart();
    expect(loadedCart?.items.single.qty, 2);
    expect(loadedCart?.note, 'Pedas');
    await repos.carts.clearCurrentCart();
    expect(await repos.carts.getCurrentCart(), isNull);
  });
}
