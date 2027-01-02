-- ECO POS Cloudflare D1 Initial Schema (0001_init.sql)
-- Mirror relasional dari lib/data/local/tables.dart ditambah isolasi multi-toko
-- (store_id) dan cursor sinkronisasi server (server_updated_at).
-- Tabel lokal perangkat (active_carts, printers, sync_outbox) sengaja TIDAK dibuat di D1.

-- =============================================================================
-- 1. Cloud Auth, Pairing, Idempotency & Media Metadata (5 tabel)
-- =============================================================================

CREATE TABLE IF NOT EXISTS stores (
  id TEXT PRIMARY KEY,
  name TEXT NOT NULL,
  email TEXT NOT NULL UNIQUE,
  password_hash TEXT NOT NULL,
  created_at INTEGER NOT NULL,
  updated_at INTEGER NOT NULL
);

CREATE TABLE IF NOT EXISTS devices (
  id TEXT PRIMARY KEY,
  store_id TEXT NOT NULL REFERENCES stores(id) ON DELETE CASCADE,
  name TEXT NOT NULL,
  platform TEXT NOT NULL DEFAULT 'android',
  token_hash TEXT NOT NULL,
  last_sync_at INTEGER,
  created_at INTEGER NOT NULL,
  revoked_at INTEGER
);
CREATE INDEX IF NOT EXISTS idx_devices_store_id ON devices (store_id);
CREATE INDEX IF NOT EXISTS idx_devices_token_hash ON devices (token_hash);

CREATE TABLE IF NOT EXISTS pairing_codes (
  code TEXT PRIMARY KEY,
  store_id TEXT NOT NULL REFERENCES stores(id) ON DELETE CASCADE,
  created_by_device_id TEXT,
  expires_at INTEGER NOT NULL,
  used_at INTEGER,
  used_by_device_id TEXT,
  created_at INTEGER NOT NULL
);
CREATE INDEX IF NOT EXISTS idx_pairing_codes_store_expires
  ON pairing_codes (store_id, expires_at);

CREATE TABLE IF NOT EXISTS sync_processed_ops (
  op_id TEXT PRIMARY KEY,
  store_id TEXT NOT NULL REFERENCES stores(id) ON DELETE CASCADE,
  device_id TEXT NOT NULL,
  entity_type TEXT NOT NULL,
  entity_id TEXT NOT NULL,
  processed_at INTEGER NOT NULL
);
CREATE INDEX IF NOT EXISTS idx_sync_processed_ops_store_processed
  ON sync_processed_ops (store_id, processed_at);

CREATE TABLE IF NOT EXISTS media_objects (
  key TEXT PRIMARY KEY,
  store_id TEXT NOT NULL REFERENCES stores(id) ON DELETE CASCADE,
  content_type TEXT NOT NULL,
  size_bytes INTEGER NOT NULL,
  uploaded_by_device_id TEXT,
  created_at INTEGER NOT NULL
);
CREATE INDEX IF NOT EXISTS idx_media_objects_store_created
  ON media_objects (store_id, created_at);

-- =============================================================================
-- 2. Pengaturan & Master Data (4 tabel)
-- =============================================================================

CREATE TABLE IF NOT EXISTS app_settings (
  store_id TEXT NOT NULL REFERENCES stores(id) ON DELETE CASCADE,
  key TEXT NOT NULL,
  value TEXT NOT NULL,
  updated_at INTEGER NOT NULL,
  server_updated_at INTEGER NOT NULL,
  deleted_at INTEGER,
  device_id TEXT NOT NULL DEFAULT 'local',
  PRIMARY KEY (store_id, key)
);
CREATE INDEX IF NOT EXISTS idx_app_settings_sync
  ON app_settings (store_id, server_updated_at, key);

CREATE TABLE IF NOT EXISTS categories (
  id TEXT PRIMARY KEY,
  store_id TEXT NOT NULL REFERENCES stores(id) ON DELETE CASCADE,
  name TEXT NOT NULL,
  color_value INTEGER NOT NULL,
  sort_order INTEGER NOT NULL DEFAULT 0,
  updated_at INTEGER NOT NULL,
  server_updated_at INTEGER NOT NULL,
  deleted_at INTEGER,
  device_id TEXT NOT NULL DEFAULT 'local'
);
CREATE INDEX IF NOT EXISTS idx_categories_sync
  ON categories (store_id, server_updated_at, id);

CREATE TABLE IF NOT EXISTS units (
  id TEXT PRIMARY KEY,
  store_id TEXT NOT NULL REFERENCES stores(id) ON DELETE CASCADE,
  name TEXT NOT NULL,
  is_fraction INTEGER NOT NULL DEFAULT 0,
  updated_at INTEGER NOT NULL,
  server_updated_at INTEGER NOT NULL,
  deleted_at INTEGER,
  device_id TEXT NOT NULL DEFAULT 'local'
);
CREATE INDEX IF NOT EXISTS idx_units_sync
  ON units (store_id, server_updated_at, id);

CREATE TABLE IF NOT EXISTS payment_methods (
  id TEXT PRIMARY KEY,
  store_id TEXT NOT NULL REFERENCES stores(id) ON DELETE CASCADE,
  name TEXT NOT NULL,
  is_default INTEGER NOT NULL DEFAULT 0,
  updated_at INTEGER NOT NULL,
  server_updated_at INTEGER NOT NULL,
  deleted_at INTEGER,
  device_id TEXT NOT NULL DEFAULT 'local'
);
CREATE INDEX IF NOT EXISTS idx_payment_methods_sync
  ON payment_methods (store_id, server_updated_at, id);

-- =============================================================================
-- 3. Produk, Varian, Harga Grosir & Pilihan (4 tabel)
-- =============================================================================

CREATE TABLE IF NOT EXISTS products (
  id TEXT PRIMARY KEY,
  store_id TEXT NOT NULL REFERENCES stores(id) ON DELETE CASCADE,
  name TEXT NOT NULL,
  sku TEXT,
  barcode TEXT,
  category_id TEXT,
  sales_price REAL NOT NULL DEFAULT 0,
  product_cost REAL NOT NULL DEFAULT 0,
  stock REAL NOT NULL DEFAULT 0,
  warning_limit REAL NOT NULL DEFAULT 0,
  unit TEXT NOT NULL DEFAULT 'pcs',
  is_featured INTEGER NOT NULL DEFAULT 0,
  unlimited INTEGER NOT NULL DEFAULT 1,
  has_variants INTEGER NOT NULL DEFAULT 0,
  wholesale_enabled INTEGER NOT NULL DEFAULT 0,
  image_key TEXT,
  updated_at INTEGER NOT NULL,
  server_updated_at INTEGER NOT NULL,
  deleted_at INTEGER,
  device_id TEXT NOT NULL DEFAULT 'local'
);
CREATE INDEX IF NOT EXISTS idx_products_store_name ON products (store_id, name);
CREATE INDEX IF NOT EXISTS idx_products_store_sku ON products (store_id, sku);
CREATE INDEX IF NOT EXISTS idx_products_store_barcode ON products (store_id, barcode);
CREATE INDEX IF NOT EXISTS idx_products_store_category_id ON products (store_id, category_id);
CREATE INDEX IF NOT EXISTS idx_products_store_deleted_at ON products (store_id, deleted_at);
CREATE INDEX IF NOT EXISTS idx_products_sync
  ON products (store_id, server_updated_at, id);

CREATE TABLE IF NOT EXISTS product_variants (
  id TEXT PRIMARY KEY,
  store_id TEXT NOT NULL REFERENCES stores(id) ON DELETE CASCADE,
  parent_product_id TEXT NOT NULL REFERENCES products(id),
  parent_sku TEXT,
  name TEXT NOT NULL,
  sku TEXT,
  barcode TEXT,
  sales_price REAL NOT NULL DEFAULT 0,
  product_cost REAL NOT NULL DEFAULT 0,
  stock REAL NOT NULL DEFAULT 0,
  warning_limit REAL NOT NULL DEFAULT 0,
  unit TEXT NOT NULL DEFAULT 'pcs',
  unlimited INTEGER NOT NULL DEFAULT 1,
  image_key TEXT,
  updated_at INTEGER NOT NULL,
  server_updated_at INTEGER NOT NULL,
  deleted_at INTEGER,
  device_id TEXT NOT NULL DEFAULT 'local'
);
CREATE INDEX IF NOT EXISTS idx_product_variants_store_parent
  ON product_variants (store_id, parent_product_id);
CREATE INDEX IF NOT EXISTS idx_product_variants_store_sku
  ON product_variants (store_id, sku);
CREATE INDEX IF NOT EXISTS idx_product_variants_store_barcode
  ON product_variants (store_id, barcode);
CREATE INDEX IF NOT EXISTS idx_product_variants_sync
  ON product_variants (store_id, server_updated_at, id);

CREATE TABLE IF NOT EXISTS product_wholesales (
  id TEXT PRIMARY KEY,
  store_id TEXT NOT NULL REFERENCES stores(id) ON DELETE CASCADE,
  product_id TEXT REFERENCES products(id),
  variant_id TEXT REFERENCES product_variants(id),
  parent_sku TEXT,
  minimum_qty REAL NOT NULL,
  sales_price REAL NOT NULL,
  updated_at INTEGER NOT NULL,
  server_updated_at INTEGER NOT NULL,
  deleted_at INTEGER,
  device_id TEXT NOT NULL DEFAULT 'local'
);
CREATE INDEX IF NOT EXISTS idx_product_wholesales_store_product
  ON product_wholesales (store_id, product_id);
CREATE INDEX IF NOT EXISTS idx_product_wholesales_store_variant
  ON product_wholesales (store_id, variant_id);
CREATE INDEX IF NOT EXISTS idx_product_wholesales_sync
  ON product_wholesales (store_id, server_updated_at, id);

CREATE TABLE IF NOT EXISTS product_options (
  id TEXT PRIMARY KEY,
  store_id TEXT NOT NULL REFERENCES stores(id) ON DELETE CASCADE,
  product_id TEXT NOT NULL REFERENCES products(id),
  parent_sku TEXT,
  title TEXT NOT NULL DEFAULT 'Pilihan',
  name TEXT NOT NULL,
  sales_price REAL NOT NULL DEFAULT 0,
  product_cost REAL NOT NULL DEFAULT 0,
  updated_at INTEGER NOT NULL,
  server_updated_at INTEGER NOT NULL,
  deleted_at INTEGER,
  device_id TEXT NOT NULL DEFAULT 'local'
);
CREATE INDEX IF NOT EXISTS idx_product_options_store_product
  ON product_options (store_id, product_id);
CREATE INDEX IF NOT EXISTS idx_product_options_sync
  ON product_options (store_id, server_updated_at, id);

-- =============================================================================
-- 4. Pelanggan & Diskon (3 tabel)
-- =============================================================================

CREATE TABLE IF NOT EXISTS customers (
  id TEXT PRIMARY KEY,
  store_id TEXT NOT NULL REFERENCES stores(id) ON DELETE CASCADE,
  name TEXT NOT NULL,
  phone TEXT NOT NULL DEFAULT '',
  barcode TEXT NOT NULL DEFAULT '',
  email TEXT NOT NULL DEFAULT '',
  address TEXT NOT NULL DEFAULT '',
  updated_at INTEGER NOT NULL,
  server_updated_at INTEGER NOT NULL,
  deleted_at INTEGER,
  device_id TEXT NOT NULL DEFAULT 'local'
);
CREATE INDEX IF NOT EXISTS idx_customers_store_name ON customers (store_id, name);
CREATE INDEX IF NOT EXISTS idx_customers_store_phone ON customers (store_id, phone);
CREATE INDEX IF NOT EXISTS idx_customers_store_barcode ON customers (store_id, barcode);
CREATE INDEX IF NOT EXISTS idx_customers_sync
  ON customers (store_id, server_updated_at, id);

CREATE TABLE IF NOT EXISTS discounts (
  id TEXT PRIMARY KEY,
  store_id TEXT NOT NULL REFERENCES stores(id) ON DELETE CASCADE,
  name TEXT NOT NULL,
  promo_code TEXT NOT NULL DEFAULT '',
  description TEXT NOT NULL DEFAULT '',
  is_percent INTEGER NOT NULL DEFAULT 0,
  value REAL NOT NULL DEFAULT 0,
  restrict_to_products INTEGER NOT NULL DEFAULT 0,
  updated_at INTEGER NOT NULL,
  server_updated_at INTEGER NOT NULL,
  deleted_at INTEGER,
  device_id TEXT NOT NULL DEFAULT 'local'
);
CREATE INDEX IF NOT EXISTS idx_discounts_sync
  ON discounts (store_id, server_updated_at, id);

CREATE TABLE IF NOT EXISTS discount_products (
  store_id TEXT NOT NULL REFERENCES stores(id) ON DELETE CASCADE,
  discount_id TEXT NOT NULL REFERENCES discounts(id),
  product_id TEXT NOT NULL REFERENCES products(id),
  updated_at INTEGER NOT NULL,
  server_updated_at INTEGER NOT NULL,
  deleted_at INTEGER,
  device_id TEXT NOT NULL DEFAULT 'local',
  PRIMARY KEY (store_id, discount_id, product_id)
);
CREATE INDEX IF NOT EXISTS idx_discount_products_sync
  ON discount_products (store_id, server_updated_at, discount_id, product_id);

-- =============================================================================
-- 5. Transaksi, Pembayaran & Buku Besar Stok (4 tabel)
-- =============================================================================

CREATE TABLE IF NOT EXISTS transactions (
  id TEXT PRIMARY KEY,
  store_id TEXT NOT NULL REFERENCES stores(id) ON DELETE CASCADE,
  invoice TEXT NOT NULL,
  type TEXT NOT NULL DEFAULT 'INCOME',
  status TEXT NOT NULL DEFAULT 'LUNAS',
  subtotal REAL NOT NULL DEFAULT 0,
  discount_amount REAL NOT NULL DEFAULT 0,
  shipping_fee REAL NOT NULL DEFAULT 0,
  service_fee REAL NOT NULL DEFAULT 0,
  tax_amount REAL NOT NULL DEFAULT 0,
  total REAL NOT NULL DEFAULT 0,
  total_cost REAL NOT NULL DEFAULT 0,
  paid REAL NOT NULL DEFAULT 0,
  change_amount REAL NOT NULL DEFAULT 0,
  payment_method TEXT NOT NULL DEFAULT 'Cash',
  customer_id TEXT,
  customer_name TEXT NOT NULL DEFAULT 'Tidak ada',
  note TEXT NOT NULL DEFAULT '',
  print_note INTEGER NOT NULL DEFAULT 1,
  queue_number INTEGER,
  created_at INTEGER NOT NULL,
  updated_at INTEGER NOT NULL,
  server_updated_at INTEGER NOT NULL,
  deleted_at INTEGER,
  device_id TEXT NOT NULL DEFAULT 'local'
);
CREATE INDEX IF NOT EXISTS idx_transactions_store_created_at
  ON transactions (store_id, created_at);
CREATE INDEX IF NOT EXISTS idx_transactions_store_invoice
  ON transactions (store_id, invoice);
CREATE INDEX IF NOT EXISTS idx_transactions_store_status
  ON transactions (store_id, status);
CREATE INDEX IF NOT EXISTS idx_transactions_store_type
  ON transactions (store_id, type);
CREATE INDEX IF NOT EXISTS idx_transactions_sync
  ON transactions (store_id, server_updated_at, id);

CREATE TABLE IF NOT EXISTS transaction_items (
  id TEXT PRIMARY KEY,
  store_id TEXT NOT NULL REFERENCES stores(id) ON DELETE CASCADE,
  transaction_id TEXT NOT NULL REFERENCES transactions(id),
  product_id TEXT,
  variant_id TEXT,
  product_name TEXT NOT NULL,
  category_name TEXT NOT NULL DEFAULT 'Tanpa Kategori',
  sku TEXT,
  unit TEXT NOT NULL DEFAULT 'pcs',
  unit_price REAL NOT NULL DEFAULT 0,
  cost_price REAL NOT NULL DEFAULT 0,
  qty REAL NOT NULL DEFAULT 1,
  discount_amount REAL NOT NULL DEFAULT 0,
  subtotal REAL NOT NULL DEFAULT 0,
  options_json TEXT NOT NULL DEFAULT '[]',
  server_updated_at INTEGER NOT NULL
);
CREATE INDEX IF NOT EXISTS idx_transaction_items_store_trx
  ON transaction_items (store_id, transaction_id);
CREATE INDEX IF NOT EXISTS idx_transaction_items_store_product
  ON transaction_items (store_id, product_id);
CREATE INDEX IF NOT EXISTS idx_transaction_items_sync
  ON transaction_items (store_id, server_updated_at, id);

CREATE TABLE IF NOT EXISTS transaction_payments (
  id TEXT PRIMARY KEY,
  store_id TEXT NOT NULL REFERENCES stores(id) ON DELETE CASCADE,
  transaction_id TEXT NOT NULL REFERENCES transactions(id),
  amount REAL NOT NULL,
  method TEXT NOT NULL,
  note TEXT NOT NULL DEFAULT '',
  paid_at INTEGER NOT NULL,
  server_updated_at INTEGER NOT NULL,
  device_id TEXT NOT NULL DEFAULT 'local'
);
CREATE INDEX IF NOT EXISTS idx_transaction_payments_store_trx
  ON transaction_payments (store_id, transaction_id);
CREATE INDEX IF NOT EXISTS idx_transaction_payments_sync
  ON transaction_payments (store_id, server_updated_at, id);

CREATE TABLE IF NOT EXISTS stock_movements (
  id TEXT PRIMARY KEY,
  store_id TEXT NOT NULL REFERENCES stores(id) ON DELETE CASCADE,
  product_id TEXT NOT NULL REFERENCES products(id),
  variant_id TEXT,
  delta REAL NOT NULL,
  reason TEXT NOT NULL,
  ref_id TEXT,
  note TEXT NOT NULL DEFAULT '',
  created_at INTEGER NOT NULL,
  server_updated_at INTEGER NOT NULL,
  device_id TEXT NOT NULL DEFAULT 'local'
);
CREATE INDEX IF NOT EXISTS idx_stock_movements_store_product
  ON stock_movements (store_id, product_id);
CREATE INDEX IF NOT EXISTS idx_stock_movements_store_variant
  ON stock_movements (store_id, variant_id);
CREATE INDEX IF NOT EXISTS idx_stock_movements_store_created_at
  ON stock_movements (store_id, created_at);
CREATE INDEX IF NOT EXISTS idx_stock_movements_sync
  ON stock_movements (store_id, server_updated_at, id);
