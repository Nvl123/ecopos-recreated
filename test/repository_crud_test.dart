import 'package:drift/drift.dart' show Value;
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

  Future<int> outboxCount() async =>
      (await db.select(db.syncOutbox).get()).length;

  group('CategoryRepository', () {
    test('create, read, update, reorder, soft delete, dan restore', () async {
      await repos.categories.upsert(
        const CategoryItem(
          id: 'c1',
          name: '  Minuman ',
          color: Color(0xFF112233),
        ),
        sortOrder: 2,
      );
      await repos.categories.upsert(
        const CategoryItem(id: 'c2', name: 'Snack', color: Color(0xFF445566)),
        sortOrder: 1,
      );

      var all = await repos.categories.getAll();
      expect(all.map((c) => c.id).toList(), ['c2', 'c1']);
      expect(all.last.name, 'Minuman');
      expect((await repos.categories.findByName('minuman'))?.id, 'c1');
      expect(await repos.categories.findByName('   '), isNull);
      expect(await repos.categories.findByName('tidak ada'), isNull);

      // Update tanpa sortOrder mempertahankan urutan lama.
      await repos.categories.upsert(
        const CategoryItem(
          id: 'c1',
          name: 'Minuman Dingin',
          color: Color(0xFF778899),
        ),
      );
      final updated = await repos.categories.findByName('minuman dingin');
      expect(updated?.color, const Color(0xFF778899));

      await repos.categories.reorder(['c1', 'c2']);
      all = await repos.categories.getAll();
      expect(all.map((c) => c.id).toList(), ['c1', 'c2']);

      await repos.categories.softDelete('c1');
      expect(await repos.categories.findByName('Minuman Dingin'), isNull);
      expect((await repos.categories.getAll()).map((c) => c.id), ['c2']);

      // Upsert ulang memulihkan kategori yang sudah dihapus.
      await repos.categories.upsert(
        const CategoryItem(id: 'c1', name: 'Minuman', color: Color(0xFFAABBCC)),
      );
      expect((await repos.categories.getAll()).length, 2);

      // 2 upsert awal + 1 update + 2 reorder + 1 delete + 1 restore.
      expect(await outboxCount(), 7);
    });

    test('upsertBatch menyimpan urutan dan outbox opsional', () async {
      await repos.categories.upsertBatch(const [
        CategoryItem(id: 'b1', name: 'A', color: Color(0xFF000001)),
        CategoryItem(id: 'b2', name: 'B', color: Color(0xFF000002)),
      ], recordOutbox: true);
      expect((await repos.categories.getAll()).map((c) => c.id), ['b1', 'b2']);
      expect(await outboxCount(), 2);

      await repos.categories.upsertBatch(const []);
      expect(await outboxCount(), 2);
    });
  });

  group('UnitRepository', () {
    test('CRUD satuan, batch, dan soft delete', () async {
      await repos.units.upsert(
        const UnitItem(id: 'u1', name: 'pcs', isFraction: false),
      );
      await repos.units.upsert(
        const UnitItem(id: 'u2', name: 'kg', isFraction: true),
      );

      expect((await repos.units.getAll()).map((u) => u.name), ['kg', 'pcs']);
      expect((await repos.units.findByName('KG'))?.isFraction, isTrue);
      expect(await repos.units.findByName(''), isNull);

      await repos.units.upsert(
        const UnitItem(id: 'u1', name: 'pack', isFraction: true),
      );
      final updated = await repos.units.findByName('pack');
      expect(updated?.isFraction, isTrue);

      await repos.units.upsertBatch(const [
        UnitItem(id: 'u3', name: 'liter', isFraction: true),
        UnitItem(id: 'u4', name: 'dus'),
      ], recordOutbox: true);
      expect(await repos.units.findByName('liter'), isNotNull);
      expect(await repos.units.findByName('dus'), isNotNull);
      expect(await outboxCount(), 5);

      await repos.units.softDelete('u2');
      expect(await repos.units.findByName('kg'), isNull);
      expect((await repos.units.getAll()).length, 3);
      expect(await outboxCount(), 6);

      await repos.units.upsert(
        const UnitItem(id: 'u5', name: 'box'),
        recordOutbox: false,
      );
      expect(await outboxCount(), 6);
    });
  });

  group('PaymentMethodRepository', () {
    test('CRUD, Cash otomatis default, dan perlindungan hapus', () async {
      await repos.paymentMethods.upsert(
        const PaymentMethodItem(id: 'pm-cash', name: 'Cash'),
      );
      await repos.paymentMethods.upsert(
        const PaymentMethodItem(id: 'pm-debit', name: 'Kartu Debit'),
      );

      var all = await repos.paymentMethods.getAll();
      expect(all.first.name, 'Cash');
      expect(all.first.isDefault, isTrue);
      expect(all.last.name, 'Kartu Debit');

      await repos.paymentMethods.upsert(
        const PaymentMethodItem(id: 'pm-debit', name: 'Kartu Kredit'),
      );
      expect(
        (await repos.paymentMethods.getAll()).map((p) => p.name),
        contains('Kartu Kredit'),
      );

      await repos.paymentMethods.upsertBatch(const [
        PaymentMethodItem(id: 'pm-ovo', name: 'OVO'),
        PaymentMethodItem(id: 'pm-vip', name: 'VIP', isDefault: true),
      ], recordOutbox: true);
      expect(await repos.paymentMethods.getAll(), hasLength(4));
      expect(await outboxCount(), 5);

      expect(await repos.paymentMethods.softDelete('pm-cash'), isFalse);
      expect(await repos.paymentMethods.softDelete('pm-vip'), isFalse);
      expect(await repos.paymentMethods.softDelete('tidak-ada'), isFalse);
      expect(await repos.paymentMethods.softDelete('pm-ovo'), isTrue);
      expect(await repos.paymentMethods.softDelete('pm-ovo'), isFalse);

      all = await repos.paymentMethods.getAll();
      expect(all.map((p) => p.id), isNot(contains('pm-ovo')));
      expect(all, hasLength(3));
      expect(await outboxCount(), 6);
    });
  });

  group('ProductRepository', () {
    Product sampleProduct({
      String id = 'p1',
      String sku = 'KP01',
      String barcode = '899123',
      String category = 'Minuman',
      int price = 15000,
      int stock = 10,
      bool trackStock = true,
      List<ProductOption> options = const [],
    }) => Product(
      id: id,
      name: 'Kopi Susu',
      sku: sku,
      barcode: barcode,
      category: category,
      price: price,
      costPrice: 8000,
      stock: stock.toDouble(),
      warningLimit: 3,
      unit: 'cup',
      trackStock: trackStock,
      options: options,
    );

    test('create, read, update opsi, dan soft delete', () async {
      await repos.products.upsert(
        sampleProduct(
          options: const [
            ProductOption(
              id: 'opt-1',
              title: 'Extra',
              name: 'Shot Espresso',
              extraPrice: 4000,
              costPrice: 1500,
            ),
            ProductOption(id: 'opt-2', title: 'Gula', name: 'Less Sugar'),
          ],
        ),
      );

      final loaded = await repos.products.getById('p1');
      expect(loaded, isNotNull);
      expect(loaded!.options, hasLength(2));
      expect(loaded.warningLimit, 3);
      expect(loaded.trackStock, isTrue);
      expect(await repos.categories.findByName('Minuman'), isNotNull);
      expect(await repos.units.findByName('cup'), isNotNull);
      expect(await repos.products.findBySku('  '), isNull);
      expect(await repos.products.findBySku('KP01'), isNotNull);
      expect(await repos.products.findByBarcode('899123'), isNotNull);
      expect((await repos.products.findBySku('kp01')), isNull);

      await repos.products.upsert(
        sampleProduct(
          price: 18000,
          category: 'Kopi',
          options: const [
            ProductOption(
              id: 'opt-2',
              title: 'Gula',
              name: 'No Sugar',
              extraPrice: 1000,
            ),
            ProductOption(id: 'opt-3', title: 'Susu', name: 'Oat Milk'),
          ],
        ),
      );

      final updated = await repos.products.getById('p1');
      expect(updated!.price, 18000);
      expect(updated.category, 'Kopi');
      expect(updated.options.map((o) => o.id).toSet(), {'opt-2', 'opt-3'});
      expect(
        updated.options.firstWhere((o) => o.id == 'opt-2').name,
        'No Sugar',
      );
      final rawOpt1 = await (db.select(
        db.productOptions,
      )..where((t) => t.id.equals('opt-1'))).getSingle();
      expect(rawOpt1.deletedAt, isNotNull);

      await repos.products.softDelete('p1');
      expect(await repos.products.getById('p1'), isNull);
      expect(await repos.products.findBySku('KP01'), isNull);
      expect(await repos.products.findByBarcode('899123'), isNull);
      expect(await repos.products.count(), 0);
      expect(await repos.products.getAll(), isEmpty);

      // Update memulihkan produk yang dihapus.
      await repos.products.upsert(sampleProduct(price: 20000));
      expect((await repos.products.getById('p1'))?.price, 20000);
    });

    test(
      'autoCreateCategoryAndUnit false memakai default tanpa master baru',
      () async {
        await repos.products.upsert(
          sampleProduct(category: 'Kategori Baru', sku: '', barcode: ''),
          autoCreateCategoryAndUnit: false,
          recordOutbox: false,
        );
        final loaded = await repos.products.getById('p1');
        expect(loaded!.category, ProductRepository.defaultCategory);
        expect(loaded.sku, isEmpty);
        expect(loaded.barcode, isEmpty);
        expect(await repos.categories.findByName('Kategori Baru'), isNull);
        expect(await repos.units.findByName('cup'), isNull);
      },
    );

    test('filter pencarian, kategori, mode stok, dan urutan harga', () async {
      await repos.products.upsert(
        sampleProduct(id: 'p1', sku: 'A1', barcode: '111', price: 20000),
        recordOutbox: false,
      );
      await repos.products.upsert(
        sampleProduct(
          id: 'p2',
          sku: 'B2',
          barcode: '222',
          category: 'Tanpa Kategori',
          price: 5000,
          trackStock: false,
        ),
        recordOutbox: false,
      );

      expect((await repos.products.getAll(query: 'A1')).single.id, 'p1');
      expect((await repos.products.getAll(query: '222')).single.id, 'p2');
      expect((await repos.products.getAll(query: 'Kopi')).length, 2);
      expect(
        (await repos.products.getAll(
          categoryName: ProductRepository.defaultCategory,
        )).single.id,
        'p2',
      );
      expect(
        (await repos.products.getAll(categoryName: 'Minuman')).single.id,
        'p1',
      );
      expect(await repos.products.getAll(categoryName: 'Tidak Ada'), isEmpty);

      expect(
        (await repos.products.getAll(stockModeOnly: true)).single.id,
        'p1',
      );
      expect(await repos.products.count(stockModeOnly: true), 1);

      expect(
        (await repos.products.getAll(
          sortOrder: 'Harga terkecil',
        )).map((p) => p.id),
        ['p2', 'p1'],
      );
      expect(
        (await repos.products.getAll(
          sortOrder: 'Harga termahal',
        )).map((p) => p.id),
        ['p1', 'p2'],
      );
      expect((await repos.products.getAll(sortOrder: 'Nama A-Z')).length, 2);
      expect(await repos.products.getAll(limit: 1, offset: 0), hasLength(1));
      expect(await repos.products.getAll(limit: 1, offset: 5), isEmpty);
    });

    test(
      'buku besar stok: adjustStock, setStock, dan no-op delta nol',
      () async {
        await repos.products.upsert(sampleProduct(), recordOutbox: false);
        await repos.products.adjustStock(
          productId: 'p1',
          delta: -3,
          reason: 'SALE',
          refId: 'trx-1',
          note: 'Penjualan',
        );
        expect((await repos.products.getById('p1'))?.stock, 7);

        await repos.products.setStock(productId: 'p1', newStock: 12);
        expect((await repos.products.getById('p1'))?.stock, 12);
        await repos.products.setStock(productId: 'p1', newStock: 12);

        final movements = await repos.products.getStockMovements('p1');
        expect(movements, hasLength(2));
        expect(movements.map((m) => m.reason).toSet(), {
          'SALE',
          'MANUAL_ADJUST',
        });
        expect(movements.map((m) => m.delta).toSet(), {-3.0, 5.0});

        // Produk tidak ada diabaikan tanpa error.
        await repos.products.adjustStock(
          productId: 'tidak-ada',
          delta: 1,
          reason: 'RESTOCK',
        );
        await repos.products.setStock(productId: 'tidak-ada', newStock: 99);

        // 2 movement + 2 outbox? product upsert recordOutbox false -> 2 outbox.
        expect(await outboxCount(), 2);
      },
    );

    test('upsertBatch kecil merekam outbox bila diminta', () async {
      final inserted = await repos.products.upsertBatch([
        sampleProduct(id: 'b1', sku: 'SKU-1'),
        sampleProduct(id: 'b2', sku: 'SKU-2'),
      ], recordOutbox: true);
      expect(inserted, 2);
      expect(await repos.products.count(), 2);
      expect(await outboxCount(), 2);
      expect(await repos.products.upsertBatch([]), 0);
    });
  });

  group('CustomerRepository', () {
    test(
      'CRUD pelanggan, pencarian, barcode, batch, dan soft delete',
      () async {
        await repos.customers.upsertBatch(const [
          Customer(
            id: 'cu1',
            name: 'Ibu Sari',
            phone: '08123',
            email: 'sari@example.com',
            barcode: 'C01',
            address: 'Jl. Melati 5',
          ),
          Customer(id: 'cu2', name: 'Pak Budi', phone: '08999'),
        ], recordOutbox: true);
        expect(await repos.customers.getAll(), hasLength(2));
        expect((await repos.customers.getAll(query: '08123')).single.id, 'cu1');
        expect((await repos.customers.getAll(query: 'sari@')).single.id, 'cu1');
        expect((await repos.customers.getAll(query: 'Budi')).single.id, 'cu2');
        expect(await repos.customers.getAll(query: 'zzz'), isEmpty);
        expect((await repos.customers.getById('cu1'))?.address, 'Jl. Melati 5');
        expect(await repos.customers.getById('cu-x'), isNull);
        expect((await repos.customers.findByBarcode(' C01 '))?.id, 'cu1');
        expect(await repos.customers.findByBarcode('   '), isNull);
        expect(await repos.customers.findByBarcode('C99'), isNull);

        await repos.customers.upsert(
          const Customer(
            id: 'cu1',
            name: 'Ibu Sari',
            phone: '08129999999',
            email: 'sari@example.com',
            barcode: 'C01',
            address: 'Jl. Mawar 7',
          ),
        );
        final updated = await repos.customers.getById('cu1');
        expect(updated!.phone, '08129999999');
        expect(updated.address, 'Jl. Mawar 7');

        await repos.customers.softDelete('cu2');
        expect(await repos.customers.getById('cu2'), isNull);
        expect(await repos.customers.findByBarcode('C01'), isNotNull);
        expect(await repos.customers.getAll(), hasLength(1));
        expect(await outboxCount(), 4);

        // Upsert ulang menghidupkan kembali pelanggan yang dihapus.
        await repos.customers.upsert(
          const Customer(id: 'cu2', name: 'Pak Budi Baru'),
          recordOutbox: false,
        );
        expect((await repos.customers.getAll()).length, 2);
        expect(await outboxCount(), 4);
      },
    );
  });

  group('DiscountRepository', () {
    test('CRUD diskon beserta relasi produk dan soft delete', () async {
      await repos.products.upsertBatch(const [
        Product(
          id: 'px1',
          name: 'Produk 1',
          sku: 'PD1',
          category: 'Tanpa Kategori',
          price: 10000,
        ),
        Product(
          id: 'px2',
          name: 'Produk 2',
          sku: 'PD2',
          category: 'Tanpa Kategori',
          price: 20000,
        ),
      ], recordOutbox: false);

      await repos.discounts.upsert(
        const DiscountItem(
          id: 'd1',
          name: 'Promo Akhir Tahun',
          promoCode: 'HEMAT10',
          description: 'Diskon 10%',
          isPercent: true,
          value: 10,
          restrictToProducts: true,
          productIds: ['px1', 'px2', 'px1'],
        ),
      );
      var loaded = await repos.discounts.getById('d1');
      expect(loaded!.promoCode, 'HEMAT10');
      expect(loaded.value, 10);
      expect(loaded.productIds.toSet(), {'px1', 'px2'});
      expect((await repos.discounts.getAll()).single.id, 'd1');

      // Update mengganti relasi produk: px1 di-soft-delete, px2 tetap ada.
      await repos.discounts.upsert(
        const DiscountItem(
          id: 'd1',
          name: 'Promo Jumat',
          promoCode: 'JUMAT',
          isPercent: false,
          value: 3000,
          restrictToProducts: true,
          productIds: ['px2'],
        ),
      );
      loaded = await repos.discounts.getById('d1');
      expect(loaded!.name, 'Promo Jumat');
      expect(loaded.isPercent, isFalse);
      expect(loaded.value, 3000);
      expect(loaded.productIds, ['px2']);
      final rawLinks = await db.select(db.discountProducts).get();
      expect(
        rawLinks.firstWhere((l) => l.productId == 'px1').deletedAt,
        isNotNull,
      );
      expect(
        rawLinks.firstWhere((l) => l.productId == 'px2').deletedAt,
        isNull,
      );

      // Kosongkan daftar produk -> semua relasi soft delete.
      await repos.discounts.upsert(
        const DiscountItem(
          id: 'd1',
          name: 'Promo Jumat',
          restrictToProducts: false,
        ),
      );
      expect((await repos.discounts.getById('d1'))!.productIds, isEmpty);

      await repos.discounts.softDelete('d1');
      expect(await repos.discounts.getById('d1'), isNull);
      expect(await repos.discounts.getAll(), isEmpty);
      final afterDelete = await db.select(db.discountProducts).get();
      expect(afterDelete.every((l) => l.deletedAt != null), isTrue);
      expect(await outboxCount(), 4);
    });
  });

  group('TransactionRepository', () {
    Future<Product> seedProduct({
      String id = 'pt1',
      int stock = 10,
      bool trackStock = true,
      int price = 10000,
      int costPrice = 4000,
    }) async {
      final product = Product(
        id: id,
        name: 'Teh Botol',
        sku: 'TB-$id',
        category: 'Minuman',
        price: price,
        costPrice: costPrice,
        stock: stock.toDouble(),
        trackStock: trackStock,
      );
      await repos.products.upsert(product, recordOutbox: false);
      return product;
    }

    test(
      'create menghitung total, status, pembayaran, stok, dan outbox',
      () async {
        final p1 = await seedProduct();
        final p2 = await seedProduct(
          id: 'pt2',
          stock: 5,
          trackStock: false,
          price: 10000,
          costPrice: 2000,
        );
        final createdAt = DateTime(2026, 12, 30, 10, 30);
        final record = TransactionRecord(
          id: 'trx-1',
          invoice: 'IN/20261230/001',
          items: [
            CartItem(product: p1, qty: 2),
            CartItem(product: p2, qty: 1),
          ],
          paid: 30000,
          method: 'Cash',
          customer: 'Ibu Sari',
          note: 'Catatan awal',
          createdAt: createdAt,
        );

        await repos.transactions.create(
          record,
          discountAmount: 2000,
          shippingFee: 1000,
          serviceFee: 500,
          taxAmount: 500,
          queueNumber: 7,
          customerId: 'cu1',
          adjustStock: true,
        );

        final loaded = await repos.transactions.getById('trx-1');
        expect(loaded, isNotNull);
        expect(loaded!.status, 'LUNAS');
        expect(loaded.paid, 30000);
        expect(loaded.customer, 'Ibu Sari');
        expect(loaded.method, 'Cash');
        expect(loaded.note, 'Catatan awal');
        expect(loaded.createdAt, createdAt);
        expect(loaded.items, hasLength(2));

        final raw = await (db.select(
          db.transactions,
        )..where((t) => t.id.equals('trx-1'))).getSingle();
        expect(raw.subtotal, 30000);
        expect(raw.discountAmount, 2000);
        expect(raw.shippingFee, 1000);
        expect(raw.serviceFee, 500);
        expect(raw.taxAmount, 500);
        expect(raw.total, 30000);
        expect(raw.totalCost, 10000);
        expect(raw.changeAmount, 0);
        expect(raw.queueNumber, 7);
        expect(raw.customerId, 'cu1');
        expect(raw.type, 'INCOME');

        // Stok produk ber-trackStock berkurang; produk unlimited tetap.
        expect((await repos.products.getById('pt1'))?.stock, 8);
        expect((await repos.products.getById('pt2'))?.stock, 5);
        final movements = await repos.products.getStockMovements('pt1');
        expect(movements.single.delta, -2);
        expect(movements.single.reason, 'SALE');
        expect(movements.single.refId, 'trx-1');
        expect(await repos.products.getStockMovements('pt2'), isEmpty);

        final payments = await repos.transactions.getPayments('trx-1');
        expect(payments, hasLength(1));
        expect(payments.single.amount, 30000);
        expect(payments.single.note, 'Pembayaran awal');

        // Outbox: 1 movement + 1 transaksi.
        expect(await outboxCount(), 2);
      },
    );

    test(
      'status BELUM LUNAS, cicilan, updateNote, cancel restock idempoten',
      () async {
        final product = await seedProduct();
        final createdAt = DateTime(2026, 12, 30, 11);
        final record = TransactionRecord(
          id: 'trx-2',
          invoice: 'IN/20261230/002',
          items: [CartItem(product: product, qty: 3)],
          paid: 5000,
          method: 'Cash',
          createdAt: createdAt,
        );

        await repos.transactions.create(record, adjustStock: true);
        var loaded = await repos.transactions.getById('trx-2');
        expect(loaded!.status, 'BELUM LUNAS');
        expect(loaded.paid, 5000);
        expect((await repos.products.getById('pt1'))?.stock, 7);

        await repos.transactions.addPayment(
          transactionId: 'trx-2',
          amount: 10000,
          method: 'QRIS',
          note: 'Cicilan 1',
        );
        loaded = await repos.transactions.getById('trx-2');
        expect(loaded!.paid, 15000);
        expect(loaded.status, 'BELUM LUNAS');

        await repos.transactions.addPayment(
          transactionId: 'trx-2',
          amount: 17000,
          method: 'Cash',
          note: 'Pelunasan',
        );
        loaded = await repos.transactions.getById('trx-2');
        expect(loaded!.paid, 32000);
        expect(loaded.status, 'LUNAS');
        expect((await repos.transactions.getPayments('trx-2')).length, 3);
        final raw = await (db.select(
          db.transactions,
        )..where((t) => t.id.equals('trx-2'))).getSingle();
        expect(raw.changeAmount, 2000);

        // Pembayaran ke transaksi tidak ada diabaikan.
        await repos.transactions.addPayment(
          transactionId: 'tidak-ada',
          amount: 1000,
          method: 'Cash',
        );

        await repos.transactions.updateNote('trx-2', 'Diambil sore');
        expect(
          (await repos.transactions.getById('trx-2'))?.note,
          'Diambil sore',
        );

        final outboxBeforeCancel = await outboxCount();
        await repos.transactions.cancel('trx-2', restock: true);
        expect(
          (await repos.transactions.getById('trx-2'))?.status,
          'DIBATALKAN',
        );
        expect((await repos.products.getById('pt1'))?.stock, 10);
        final movements = await repos.products.getStockMovements('pt1');
        expect(movements.map((m) => m.reason).toSet(), {
          'SALE',
          'CANCEL_RESTOCK',
        });
        expect(
          movements.firstWhere((m) => m.reason == 'CANCEL_RESTOCK').delta,
          3,
        );
        expect(await outboxCount(), outboxBeforeCancel + 2);

        // Cancel kedua tidak menggandakan restock maupun outbox.
        await repos.transactions.cancel('trx-2', restock: true);
        expect((await repos.products.getById('pt1'))?.stock, 10);
        expect(await repos.products.getStockMovements('pt1'), hasLength(2));
        expect(await outboxCount(), outboxBeforeCancel + 2);

        // addPayment setelah dibatalkan tidak mengubah status.
        await repos.transactions.addPayment(
          transactionId: 'trx-2',
          amount: 1000,
          method: 'Cash',
        );
        expect(
          (await repos.transactions.getById('trx-2'))?.status,
          'DIBATALKAN',
        );
      },
    );

    test(
      'cancel tanpa restock dan autoNote hanya mengisi catatan kosong',
      () async {
        final product = await seedProduct();
        await repos.transactions.create(
          TransactionRecord(
            id: 'trx-3',
            invoice: 'IN/20261230/003',
            items: [CartItem(product: product, qty: 2)],
            paid: 20000,
            method: 'Cash',
            createdAt: DateTime(2026, 12, 30, 12),
          ),
          adjustStock: true,
          recordOutbox: false,
        );

        await repos.transactions.cancel(
          'trx-3',
          restock: false,
          autoNote: 'Dibatalkan oleh kasir',
          recordOutbox: false,
        );
        expect((await repos.products.getById('pt1'))?.stock, 8);
        expect(
          (await repos.products.getStockMovements('pt1')).map((m) => m.reason),
          ['SALE'],
        );
        expect(
          (await repos.transactions.getById('trx-3'))?.note,
          'Dibatalkan oleh kasir',
        );

        // Catatan yang sudah terisi tidak ditimpa autoNote.
        await repos.transactions.create(
          TransactionRecord(
            id: 'trx-4',
            invoice: 'IN/20261230/004',
            items: [CartItem(product: product, qty: 1)],
            paid: 0,
            method: 'Cash',
            note: 'Catatan asli',
            createdAt: DateTime(2026, 12, 30, 13),
          ),
          recordOutbox: false,
        );
        expect(
          (await repos.transactions.getById('trx-4'))?.status,
          'BELUM LUNAS',
        );
        await repos.transactions.cancel(
          'trx-4',
          autoNote: 'Tidak dipakai',
          recordOutbox: false,
        );
        expect(
          (await repos.transactions.getById('trx-4'))?.note,
          'Catatan asli',
        );
      },
    );

    test(
      'getAll mendukung filter tanggal, tipe, batal, query, dan urutan',
      () async {
        final product = await seedProduct(stock: 50);
        await repos.transactions.create(
          TransactionRecord(
            id: 't1',
            invoice: 'IN/20261230/001',
            items: [CartItem(product: product, qty: 1)],
            paid: 10000,
            method: 'Cash',
            customer: 'Ibu Sari',
            createdAt: DateTime(2026, 12, 30, 10),
          ),
          recordOutbox: false,
        );
        await repos.transactions.create(
          TransactionRecord(
            id: 't2',
            invoice: 'IN/20261231/001',
            items: [CartItem(product: product, qty: 1)],
            paid: 10000,
            method: 'QRIS',
            customer: 'Pak Budi',
            note: 'Ambil sendiri',
            createdAt: DateTime(2026, 12, 31, 9),
          ),
          recordOutbox: false,
        );
        await repos.transactions.create(
          TransactionRecord(
            id: 't3',
            invoice: 'EX/20270101/001',
            items: [CartItem(product: product, qty: 1)],
            paid: 10000,
            method: 'Cash',
            createdAt: DateTime(2027, 1, 1, 8),
          ),
          type: 'EXPENSE',
          recordOutbox: false,
        );

        expect((await repos.transactions.getAll()).map((t) => t.id), [
          't3',
          't2',
          't1',
        ]);
        expect(
          (await repos.transactions.getAll(
            from: DateTime(2026, 12, 30),
            to: DateTime(2026, 12, 30),
          )).map((t) => t.id),
          ['t1'],
        );
        expect(
          (await repos.transactions.getAll(
            from: DateTime(2026, 12, 31),
            to: DateTime(2027, 1, 1),
          )).map((t) => t.id),
          ['t3', 't2'],
        );
        expect(
          (await repos.transactions.getAll(type: 'EXPENSE')).single.id,
          't3',
        );
        expect(
          (await repos.transactions.getAll(query: 'sari')).single.id,
          't1',
        );
        expect(
          (await repos.transactions.getAll(query: 'qris')).single.id,
          't2',
        );
        expect(
          (await repos.transactions.getAll(query: 'Ambil sendiri')).single.id,
          't2',
        );
        expect((await repos.transactions.getAll(query: 'Teh Botol')).length, 3);
        expect(await repos.transactions.getAll(query: 'zzz'), isEmpty);

        await repos.transactions.cancel('t2', recordOutbox: false);
        expect(
          (await repos.transactions.getAll(
            includeCancelled: false,
          )).map((t) => t.id),
          ['t3', 't1'],
        );
        expect((await repos.transactions.getAll()).length, 3);
      },
    );
  });

  group('SettingsRepository', () {
    test('set, get, update, getAll, parsing tipe, dan outbox', () async {
      expect(await repos.settings.getAll(), isEmpty);
      expect(await repos.settings.getString('currency'), isNull);
      expect(await repos.settings.getBool('useDecimal'), isNull);
      expect(await repos.settings.getInt('taxPercent'), isNull);

      await repos.settings.setValues({
        'currency': 'IDR',
        'useDecimal': true,
        'flagOne': '1',
        'flagFalse': false,
        'flagZero': '0',
        'flagInvalid': 'yes',
        'taxPercent': 11,
      });
      expect(await repos.settings.getString('currency'), 'IDR');
      expect(await repos.settings.getBool('useDecimal'), isTrue);
      expect(await repos.settings.getBool('flagOne'), isTrue);
      expect(await repos.settings.getBool('flagFalse'), isFalse);
      expect(await repos.settings.getBool('flagZero'), isFalse);
      expect(await repos.settings.getBool('flagInvalid'), isNull);
      expect(await repos.settings.getInt('taxPercent'), 11);
      expect(await repos.settings.getInt('currency'), isNull);
      expect((await repos.settings.getAll()).length, 7);
      expect(await outboxCount(), 7);

      await repos.settings.setValue('taxPercent', 12);
      expect(await repos.settings.getInt('taxPercent'), 12);
      expect((await repos.settings.getAll()).length, 7);
      expect(await outboxCount(), 8);

      await repos.settings.setValues({}, recordOutbox: true);
      await repos.settings.setValue('currency', 'USD', recordOutbox: false);
      expect(await repos.settings.getString('currency'), 'USD');
      expect(await outboxCount(), 8);
    });
  });

  group('CartRepository', () {
    const p1 = Product(
      id: 'p1',
      name: 'Indomie',
      sku: 'ID1',
      category: 'mie',
      price: 10000,
      costPrice: 7000,
      unit: 'pcs',
    );
    const p2 = Product(
      id: 'p2',
      name: 'Aqua',
      sku: 'AQ1',
      category: 'minuman',
      price: 5000,
      costPrice: 3000,
      unit: 'botol',
    );

    test(
      'save, load, update keranjang aktif dan decode item lengkap',
      () async {
        final t1 = DateTime(2026, 12, 30, 10);
        await repos.carts.saveCart(
          ActiveCartRecord(
            id: CartRepository.currentCartId,
            items: [
              CartItem(product: p1, qty: 2),
              CartItem(product: p2),
            ],
            customerId: 'cu1',
            customerName: 'Ibu Sari',
            note: 'Pedas',
            updatedAt: t1,
          ),
        );

        var loaded = await repos.carts.getCurrentCart();
        expect(loaded, isNotNull);
        expect(loaded!.items, hasLength(2));
        expect(loaded.items.first.product.id, 'p1');
        expect(loaded.items.first.product.name, 'Indomie');
        expect(loaded.items.first.product.sku, 'ID1');
        expect(loaded.items.first.product.category, 'mie');
        expect(loaded.items.first.product.price, 10000);
        expect(loaded.items.first.product.costPrice, 7000);
        expect(loaded.items.first.product.unit, 'pcs');
        expect(loaded.items.first.qty, 2);
        expect(loaded.customerId, 'cu1');
        expect(loaded.customerName, 'Ibu Sari');
        expect(loaded.note, 'Pedas');
        expect(loaded.isDraft, isFalse);
        expect(loaded.updatedAt, t1);
        expect(loaded.total, 25000);
        expect(loaded.itemCount, 3);

        final t2 = DateTime(2026, 12, 30, 11);
        await repos.carts.saveCart(
          ActiveCartRecord(
            id: CartRepository.currentCartId,
            label: 'Meja 2',
            items: [CartItem(product: p2, qty: 4)],
            customerName: 'Pak Budi',
            note: 'Tanpa es',
            isDraft: true,
            updatedAt: t2,
          ),
        );
        loaded = await repos.carts.getCurrentCart();
        expect(loaded!.label, 'Meja 2');
        expect(loaded.items.single.qty, 4);
        expect(loaded.isDraft, isTrue);
        expect(loaded.customerId, isNull);
        expect(loaded.updatedAt, t2);
        expect(await db.select(db.activeCarts).get(), hasLength(1));
      },
    );

    test('getAll filter draft, urutan terbaru, delete, dan clear', () async {
      await repos.carts.saveCart(
        ActiveCartRecord(
          id: CartRepository.currentCartId,
          items: const [],
          updatedAt: DateTime(2026, 12, 30, 10),
        ),
      );
      await repos.carts.saveCart(
        ActiveCartRecord(
          id: 'draft-1',
          label: 'Draft 1',
          items: [CartItem(product: p1, qty: 1)],
          isDraft: true,
          updatedAt: DateTime(2026, 12, 30, 11),
        ),
      );
      await repos.carts.saveCart(
        ActiveCartRecord(
          id: 'draft-2',
          label: 'Draft 2',
          items: [CartItem(product: p2, qty: 2)],
          isDraft: true,
          updatedAt: DateTime(2026, 12, 30, 12),
        ),
      );

      expect((await repos.carts.getAll()).map((c) => c.id), [
        'draft-2',
        'draft-1',
        CartRepository.currentCartId,
      ]);
      expect((await repos.carts.getAll(isDraft: true)).map((c) => c.id), [
        'draft-2',
        'draft-1',
      ]);
      expect(
        (await repos.carts.getAll(isDraft: false)).single.id,
        CartRepository.currentCartId,
      );

      await repos.carts.deleteCart('draft-1');
      expect((await repos.carts.getAll(isDraft: true)).single.id, 'draft-2');
      await repos.carts.deleteCart('tidak-ada');

      await repos.carts.clearCurrentCart();
      expect(await repos.carts.getCurrentCart(), isNull);
      expect(await repos.carts.getAll(), hasLength(1));

      // Keranjang bersifat lokal perangkat: tidak menulis sync_outbox.
      expect(await outboxCount(), 0);
    });

    test(
      'decode item dengan field opsional hilang memakai nilai default',
      () async {
        await db
            .into(db.activeCarts)
            .insert(
              ActiveCartsCompanion.insert(
                id: 'raw-1',
                itemsJson: const Value(
                  '[{"product_id":"x","name":"Produk Mentah","price":1500,"qty":2}]',
                ),
                updatedAt: DateTime(2026, 12, 30).millisecondsSinceEpoch,
              ),
            );
        final loaded = await repos.carts.getAll();
        final item = loaded.single.items.single;
        expect(item.product.id, 'x');
        expect(item.product.name, 'Produk Mentah');
        expect(item.product.sku, isEmpty);
        expect(item.product.category, 'Tanpa Kategori');
        expect(item.product.price, 1500);
        expect(item.product.costPrice, 0);
        expect(item.product.unit, 'pcs');
        expect(item.qty, 2);
      },
    );
  });

  test('EcoRepositories mengekspos seluruh 9 repository', () {
    expect(repos.categories, isA<CategoryRepository>());
    expect(repos.units, isA<UnitRepository>());
    expect(repos.paymentMethods, isA<PaymentMethodRepository>());
    expect(repos.products, isA<ProductRepository>());
    expect(repos.customers, isA<CustomerRepository>());
    expect(repos.discounts, isA<DiscountRepository>());
    expect(repos.transactions, isA<TransactionRepository>());
    expect(repos.settings, isA<SettingsRepository>());
    expect(repos.carts, isA<CartRepository>());
  });
}
