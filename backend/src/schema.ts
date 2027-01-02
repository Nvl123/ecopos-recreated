export const CLOUD_TABLES = [
  'stores',
  'devices',
  'pairing_codes',
  'sync_processed_ops',
  'media_objects',
] as const;

export const SYNCED_TABLES = [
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
] as const;

export const ALL_D1_TABLES = [...CLOUD_TABLES, ...SYNCED_TABLES] as const;

export type CloudTableName = (typeof CLOUD_TABLES)[number];
export type SyncEntityType = (typeof SYNCED_TABLES)[number];
export type D1TableName = (typeof ALL_D1_TABLES)[number];
