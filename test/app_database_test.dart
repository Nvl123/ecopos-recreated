import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:eco_pos/data/local/app_database.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AppDatabase db;

  setUp(() {
    db = AppDatabase.forTesting(NativeDatabase.memory());
  });

  tearDown(() async {
    await db.close();
  });

  test('semua 18 tabel dan index penting terbuat dengan benar', () async {
    final tableRows = await db
        .customSelect(
          "SELECT name FROM sqlite_master WHERE type = 'table' AND name NOT LIKE 'sqlite_%'",
        )
        .get();
    final tables = tableRows.map((r) => r.read<String>('name')).toSet();

    expect(
      tables,
      containsAll([
        'app_settings',
        'categories',
        'units',
        'payment_methods',
        'products',
        'product_variants',
        'product_wholesales',
        'product_options',
        'customers',
        'discounts',
        'discount_products',
        'transactions',
        'transaction_items',
        'transaction_payments',
        'stock_movements',
        'active_carts',
        'printers',
        'sync_outbox',
      ]),
    );
    expect(tables.length, 18);

    final indexRows = await db
        .customSelect(
          "SELECT name FROM sqlite_master WHERE type = 'index' AND name LIKE 'idx_%'",
        )
        .get();
    final indexes = indexRows.map((r) => r.read<String>('name')).toSet();

    expect(
      indexes,
      containsAll([
        'idx_products_name',
        'idx_products_sku',
        'idx_products_barcode',
        'idx_products_category_id',
        'idx_products_deleted_at',
        'idx_product_variants_parent_product_id',
        'idx_product_variants_sku',
        'idx_product_variants_barcode',
        'idx_product_wholesales_product_id',
        'idx_product_wholesales_variant_id',
        'idx_product_options_product_id',
        'idx_customers_name',
        'idx_customers_phone',
        'idx_customers_barcode',
        'idx_transactions_created_at',
        'idx_transactions_invoice',
        'idx_transactions_status',
        'idx_transactions_type',
        'idx_transaction_items_transaction_id',
        'idx_transaction_items_product_id',
        'idx_transaction_payments_transaction_id',
        'idx_stock_movements_product_id',
        'idx_stock_movements_created_at',
        'idx_sync_outbox_status_created_at',
      ]),
    );
  });

  test('mendukung sku nullable, varian, harga grosir, opsi, dan ledger stok', () async {
    final now = DateTime.now().millisecondsSinceEpoch;

    await db.into(db.products).insert(
          ProductsCompanion.insert(
            id: 'prod-1',
            name: '76 Royal Mangga',
            salesPrice: const Value(16000),
            productCost: const Value(14500),
            stock: const Value(10),
            warningLimit: const Value(3),
            unit: const Value('pcs'),
            unlimited: const Value(false),
            hasVariants: const Value(true),
            wholesaleEnabled: const Value(true),
            updatedAt: now,
          ),
        );

    final product = await (db.select(db.products)
          ..where((t) => t.id.equals('prod-1')))
        .getSingle();
    expect(product.sku, isNull);
    expect(product.warningLimit, 3);
    expect(product.unlimited, isFalse);

    await db.into(db.productVariants).insert(
          ProductVariantsCompanion.insert(
            id: 'var-1',
            parentProductId: 'prod-1',
            name: 'Isi 12',
            sku: const Value('76RM-12'),
            salesPrice: const Value(16000),
            unlimited: const Value(false),
            updatedAt: now,
          ),
        );

    await db.into(db.productWholesales).insert(
          ProductWholesalesCompanion.insert(
            id: 'ws-1',
            productId: const Value('prod-1'),
            minimumQty: 10,
            salesPrice: 15000,
            updatedAt: now,
          ),
        );

    await db.into(db.productOptions).insert(
          ProductOptionsCompanion.insert(
            id: 'opt-1',
            productId: 'prod-1',
            title: const Value('Extra'),
            name: 'Bungkus Kado',
            salesPrice: const Value(2000),
            productCost: const Value(500),
            updatedAt: now,
          ),
        );

    await db.into(db.stockMovements).insert(
          StockMovementsCompanion.insert(
            id: 'sm-1',
            productId: 'prod-1',
            delta: -2,
            reason: 'SALE',
            createdAt: now,
          ),
        );

    final variants = await db.select(db.productVariants).get();
    final wholesales = await db.select(db.productWholesales).get();
    final options = await db.select(db.productOptions).get();
    final movements = await db.select(db.stockMovements).get();

    expect(variants.single.name, 'Isi 12');
    expect(wholesales.single.minimumQty, 10);
    expect(options.single.title, 'Extra');
    expect(options.single.productCost, 500);
    expect(movements.single.delta, -2);
  });

  test('batch insert 1.000 produk dan pencarian nama/sku cepat', () async {
    final now = DateTime.now().millisecondsSinceEpoch;
    final companions = List.generate(
      1000,
      (i) => ProductsCompanion.insert(
        id: 'p-$i',
        name: 'Produk Toko $i',
        sku: Value(i % 5 == 0 ? null : 'ID${i.toString().padLeft(4, '0')}'),
        salesPrice: Value(1000.0 + i),
        updatedAt: now,
      ),
    );

    await db.batch((batch) {
      batch.insertAll(db.products, companions);
    });

    final totalRow = await db
        .customSelect('SELECT COUNT(*) AS c FROM products')
        .getSingle();
    expect(totalRow.read<int>('c'), 1000);

    final bySku = await (db.select(db.products)
          ..where((t) => t.sku.equals('ID0777')))
        .getSingle();
    expect(bySku.name, 'Produk Toko 777');

    final byName = await (db.select(db.products)
          ..where((t) => t.name.like('Produk Toko 99%')))
        .get();
    expect(byName.length, 11);
  });
}
