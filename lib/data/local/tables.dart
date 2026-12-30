import 'package:drift/drift.dart';

// -----------------------------------------------------------------------------
// Pengaturan & Master Data
// -----------------------------------------------------------------------------

@DataClassName('AppSettingRow')
class AppSettings extends Table {
  @override
  String get tableName => 'app_settings';

  TextColumn get key => text()();
  TextColumn get value => text()();
  IntColumn get updatedAt => integer()();
  TextColumn get deviceId => text().withDefault(const Constant('local'))();

  @override
  Set<Column<Object>> get primaryKey => {key};
}

@DataClassName('CategoryRow')
class Categories extends Table {
  @override
  String get tableName => 'categories';

  TextColumn get id => text()();
  TextColumn get name => text()();
  IntColumn get colorValue => integer()();
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();
  IntColumn get updatedAt => integer()();
  IntColumn get deletedAt => integer().nullable()();
  TextColumn get deviceId => text().withDefault(const Constant('local'))();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

@DataClassName('UnitRow')
class Units extends Table {
  @override
  String get tableName => 'units';

  TextColumn get id => text()();
  TextColumn get name => text()();
  BoolColumn get isFraction => boolean().withDefault(const Constant(false))();
  IntColumn get updatedAt => integer()();
  IntColumn get deletedAt => integer().nullable()();
  TextColumn get deviceId => text().withDefault(const Constant('local'))();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

@DataClassName('PaymentMethodRow')
class PaymentMethods extends Table {
  @override
  String get tableName => 'payment_methods';

  TextColumn get id => text()();
  TextColumn get name => text()();
  BoolColumn get isDefault => boolean().withDefault(const Constant(false))();
  IntColumn get updatedAt => integer()();
  IntColumn get deletedAt => integer().nullable()();
  TextColumn get deviceId => text().withDefault(const Constant('local'))();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

// -----------------------------------------------------------------------------
// Produk, Varian, Harga Grosir & Pilihan
// -----------------------------------------------------------------------------

@DataClassName('ProductRow')
@TableIndex(name: 'idx_products_name', columns: {#name})
@TableIndex(name: 'idx_products_sku', columns: {#sku})
@TableIndex(name: 'idx_products_barcode', columns: {#barcode})
@TableIndex(name: 'idx_products_category_id', columns: {#categoryId})
@TableIndex(name: 'idx_products_deleted_at', columns: {#deletedAt})
class Products extends Table {
  @override
  String get tableName => 'products';

  TextColumn get id => text()();
  TextColumn get name => text()();
  TextColumn get sku => text().nullable()();
  TextColumn get barcode => text().nullable()();
  TextColumn get categoryId => text().nullable()();
  RealColumn get salesPrice => real().withDefault(const Constant(0))();
  RealColumn get productCost => real().withDefault(const Constant(0))();
  RealColumn get stock => real().withDefault(const Constant(0))();
  RealColumn get warningLimit => real().withDefault(const Constant(0))();
  TextColumn get unit => text().withDefault(const Constant('pcs'))();
  BoolColumn get isFeatured => boolean().withDefault(const Constant(false))();
  BoolColumn get unlimited => boolean().withDefault(const Constant(true))();
  BoolColumn get hasVariants => boolean().withDefault(const Constant(false))();
  BoolColumn get wholesaleEnabled =>
      boolean().withDefault(const Constant(false))();
  TextColumn get imageKey => text().nullable()();
  TextColumn get imageLocalPath => text().nullable()();
  IntColumn get updatedAt => integer()();
  IntColumn get deletedAt => integer().nullable()();
  TextColumn get deviceId => text().withDefault(const Constant('local'))();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

@DataClassName('ProductVariantRow')
@TableIndex(
  name: 'idx_product_variants_parent_product_id',
  columns: {#parentProductId},
)
@TableIndex(name: 'idx_product_variants_sku', columns: {#sku})
@TableIndex(name: 'idx_product_variants_barcode', columns: {#barcode})
class ProductVariants extends Table {
  @override
  String get tableName => 'product_variants';

  TextColumn get id => text()();
  TextColumn get parentProductId => text().references(Products, #id)();
  TextColumn get parentSku => text().nullable()();
  TextColumn get name => text()();
  TextColumn get sku => text().nullable()();
  TextColumn get barcode => text().nullable()();
  RealColumn get salesPrice => real().withDefault(const Constant(0))();
  RealColumn get productCost => real().withDefault(const Constant(0))();
  RealColumn get stock => real().withDefault(const Constant(0))();
  RealColumn get warningLimit => real().withDefault(const Constant(0))();
  TextColumn get unit => text().withDefault(const Constant('pcs'))();
  BoolColumn get unlimited => boolean().withDefault(const Constant(true))();
  TextColumn get imageKey => text().nullable()();
  TextColumn get imageLocalPath => text().nullable()();
  IntColumn get updatedAt => integer()();
  IntColumn get deletedAt => integer().nullable()();
  TextColumn get deviceId => text().withDefault(const Constant('local'))();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

@DataClassName('ProductWholesaleRow')
@TableIndex(name: 'idx_product_wholesales_product_id', columns: {#productId})
@TableIndex(name: 'idx_product_wholesales_variant_id', columns: {#variantId})
class ProductWholesales extends Table {
  @override
  String get tableName => 'product_wholesales';

  TextColumn get id => text()();
  TextColumn get productId => text().nullable().references(Products, #id)();
  TextColumn get variantId =>
      text().nullable().references(ProductVariants, #id)();
  TextColumn get parentSku => text().nullable()();
  RealColumn get minimumQty => real()();
  RealColumn get salesPrice => real()();
  IntColumn get updatedAt => integer()();
  IntColumn get deletedAt => integer().nullable()();
  TextColumn get deviceId => text().withDefault(const Constant('local'))();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

@DataClassName('ProductOptionRow')
@TableIndex(name: 'idx_product_options_product_id', columns: {#productId})
class ProductOptions extends Table {
  @override
  String get tableName => 'product_options';

  TextColumn get id => text()();
  TextColumn get productId => text().references(Products, #id)();
  TextColumn get parentSku => text().nullable()();
  TextColumn get title => text().withDefault(const Constant('Pilihan'))();
  TextColumn get name => text()();
  RealColumn get salesPrice => real().withDefault(const Constant(0))();
  RealColumn get productCost => real().withDefault(const Constant(0))();
  IntColumn get updatedAt => integer()();
  IntColumn get deletedAt => integer().nullable()();
  TextColumn get deviceId => text().withDefault(const Constant('local'))();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

// -----------------------------------------------------------------------------
// Pelanggan & Diskon
// -----------------------------------------------------------------------------

@DataClassName('CustomerRow')
@TableIndex(name: 'idx_customers_name', columns: {#name})
@TableIndex(name: 'idx_customers_phone', columns: {#phone})
@TableIndex(name: 'idx_customers_barcode', columns: {#barcode})
class Customers extends Table {
  @override
  String get tableName => 'customers';

  TextColumn get id => text()();
  TextColumn get name => text()();
  TextColumn get phone => text().withDefault(const Constant(''))();
  TextColumn get barcode => text().withDefault(const Constant(''))();
  TextColumn get email => text().withDefault(const Constant(''))();
  TextColumn get address => text().withDefault(const Constant(''))();
  IntColumn get updatedAt => integer()();
  IntColumn get deletedAt => integer().nullable()();
  TextColumn get deviceId => text().withDefault(const Constant('local'))();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

@DataClassName('DiscountRow')
class Discounts extends Table {
  @override
  String get tableName => 'discounts';

  TextColumn get id => text()();
  TextColumn get name => text()();
  TextColumn get promoCode => text().withDefault(const Constant(''))();
  TextColumn get description => text().withDefault(const Constant(''))();
  BoolColumn get isPercent => boolean().withDefault(const Constant(false))();
  RealColumn get value => real().withDefault(const Constant(0))();
  BoolColumn get restrictToProducts =>
      boolean().withDefault(const Constant(false))();
  IntColumn get updatedAt => integer()();
  IntColumn get deletedAt => integer().nullable()();
  TextColumn get deviceId => text().withDefault(const Constant('local'))();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

@DataClassName('DiscountProductRow')
class DiscountProducts extends Table {
  @override
  String get tableName => 'discount_products';

  TextColumn get discountId => text().references(Discounts, #id)();
  TextColumn get productId => text().references(Products, #id)();
  IntColumn get updatedAt => integer()();
  IntColumn get deletedAt => integer().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {discountId, productId};
}

// -----------------------------------------------------------------------------
// Transaksi, Pembayaran & Buku Besar Stok
// -----------------------------------------------------------------------------

@DataClassName('TransactionRow')
@TableIndex(name: 'idx_transactions_created_at', columns: {#createdAt})
@TableIndex(name: 'idx_transactions_invoice', columns: {#invoice})
@TableIndex(name: 'idx_transactions_status', columns: {#status})
@TableIndex(name: 'idx_transactions_type', columns: {#type})
class Transactions extends Table {
  @override
  String get tableName => 'transactions';

  TextColumn get id => text()();
  TextColumn get invoice => text()();
  TextColumn get type => text().withDefault(const Constant('INCOME'))();
  TextColumn get status => text().withDefault(const Constant('LUNAS'))();
  RealColumn get subtotal => real().withDefault(const Constant(0))();
  RealColumn get discountAmount => real().withDefault(const Constant(0))();
  RealColumn get shippingFee => real().withDefault(const Constant(0))();
  RealColumn get serviceFee => real().withDefault(const Constant(0))();
  RealColumn get taxAmount => real().withDefault(const Constant(0))();
  RealColumn get total => real().withDefault(const Constant(0))();
  RealColumn get totalCost => real().withDefault(const Constant(0))();
  RealColumn get paid => real().withDefault(const Constant(0))();
  RealColumn get changeAmount => real().withDefault(const Constant(0))();
  TextColumn get paymentMethod => text().withDefault(const Constant('Cash'))();
  TextColumn get customerId => text().nullable()();
  TextColumn get customerName =>
      text().withDefault(const Constant('Tidak ada'))();
  TextColumn get note => text().withDefault(const Constant(''))();
  BoolColumn get printNote => boolean().withDefault(const Constant(true))();
  IntColumn get queueNumber => integer().nullable()();
  IntColumn get createdAt => integer()();
  IntColumn get updatedAt => integer()();
  IntColumn get deletedAt => integer().nullable()();
  TextColumn get deviceId => text().withDefault(const Constant('local'))();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

@DataClassName('TransactionItemRow')
@TableIndex(
  name: 'idx_transaction_items_transaction_id',
  columns: {#transactionId},
)
@TableIndex(name: 'idx_transaction_items_product_id', columns: {#productId})
class TransactionItems extends Table {
  @override
  String get tableName => 'transaction_items';

  TextColumn get id => text()();
  TextColumn get transactionId => text().references(Transactions, #id)();
  TextColumn get productId => text().nullable()();
  TextColumn get variantId => text().nullable()();
  TextColumn get productName => text()();
  TextColumn get categoryName =>
      text().withDefault(const Constant('Tanpa Kategori'))();
  TextColumn get sku => text().nullable()();
  TextColumn get unit => text().withDefault(const Constant('pcs'))();
  RealColumn get unitPrice => real().withDefault(const Constant(0))();
  RealColumn get costPrice => real().withDefault(const Constant(0))();
  RealColumn get qty => real().withDefault(const Constant(1))();
  RealColumn get discountAmount => real().withDefault(const Constant(0))();
  RealColumn get subtotal => real().withDefault(const Constant(0))();
  TextColumn get optionsJson => text().withDefault(const Constant('[]'))();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

@DataClassName('TransactionPaymentRow')
@TableIndex(
  name: 'idx_transaction_payments_transaction_id',
  columns: {#transactionId},
)
class TransactionPayments extends Table {
  @override
  String get tableName => 'transaction_payments';

  TextColumn get id => text()();
  TextColumn get transactionId => text().references(Transactions, #id)();
  RealColumn get amount => real()();
  TextColumn get method => text()();
  TextColumn get note => text().withDefault(const Constant(''))();
  IntColumn get paidAt => integer()();
  TextColumn get deviceId => text().withDefault(const Constant('local'))();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

@DataClassName('StockMovementRow')
@TableIndex(name: 'idx_stock_movements_product_id', columns: {#productId})
@TableIndex(name: 'idx_stock_movements_created_at', columns: {#createdAt})
class StockMovements extends Table {
  @override
  String get tableName => 'stock_movements';

  TextColumn get id => text()();
  TextColumn get productId => text().references(Products, #id)();
  TextColumn get variantId => text().nullable()();
  RealColumn get delta => real()();
  TextColumn get reason => text()();
  TextColumn get refId => text().nullable()();
  TextColumn get note => text().withDefault(const Constant(''))();
  IntColumn get createdAt => integer()();
  TextColumn get deviceId => text().withDefault(const Constant('local'))();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

// -----------------------------------------------------------------------------
// Penyimpanan Lokal Perangkat (tidak disinkronkan ke pusat)
// -----------------------------------------------------------------------------

@DataClassName('ActiveCartRow')
class ActiveCarts extends Table {
  @override
  String get tableName => 'active_carts';

  TextColumn get id => text()();
  TextColumn get label => text().withDefault(const Constant(''))();
  TextColumn get itemsJson => text().withDefault(const Constant('[]'))();
  TextColumn get customerId => text().nullable()();
  TextColumn get customerName =>
      text().withDefault(const Constant('Tidak ada'))();
  TextColumn get note => text().withDefault(const Constant(''))();
  BoolColumn get isDraft => boolean().withDefault(const Constant(false))();
  IntColumn get updatedAt => integer()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

@DataClassName('PrinterRow')
class Printers extends Table {
  @override
  String get tableName => 'printers';

  TextColumn get id => text()();
  TextColumn get name => text()();
  TextColumn get address => text()();
  IntColumn get paperSizeMm => integer().withDefault(const Constant(58))();
  BoolColumn get isDefault => boolean().withDefault(const Constant(false))();
  IntColumn get createdAt => integer()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

@DataClassName('SyncOutboxRow')
@TableIndex(
  name: 'idx_sync_outbox_status_created_at',
  columns: {#status, #createdAt},
)
class SyncOutbox extends Table {
  @override
  String get tableName => 'sync_outbox';

  TextColumn get id => text()();
  TextColumn get entityType => text()();
  TextColumn get entityId => text()();
  TextColumn get operation => text()();
  TextColumn get payloadJson => text()();
  TextColumn get status => text().withDefault(const Constant('PENDING'))();
  IntColumn get retryCount => integer().withDefault(const Constant(0))();
  TextColumn get lastError => text().nullable()();
  IntColumn get createdAt => integer()();
  IntColumn get updatedAt => integer()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}
