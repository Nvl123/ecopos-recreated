import { Hono } from 'hono';
import type { Context } from 'hono';

import { requireAuth } from './auth';
import { base64UrlToBytes, bytesToBase64Url } from './lib/crypto';
import { SYNCED_TABLES, type SyncEntityType } from './schema';
import type { AppEnv, AuthContext } from './types';

const DEFAULT_MAX_BATCH_SIZE = 500;
const HARD_MAX_BATCH_SIZE = 500;
const ALLOWED_OPERATIONS = new Set([
  'UPSERT',
  'INSERT',
  'DELETE',
  'REORDER',
  'CANCEL',
  'UPDATE_NOTE',
] as const);
const SYNCED_TABLE_SET = new Set<string>(SYNCED_TABLES);

const encoder = new TextEncoder();
const decoder = new TextDecoder();

type SyncOperation =
  | 'UPSERT'
  | 'INSERT'
  | 'DELETE'
  | 'REORDER'
  | 'CANCEL'
  | 'UPDATE_NOTE';

interface PushOperationInput {
  opId: string;
  entityType: SyncEntityType;
  entityId: string;
  operation: SyncOperation;
  payload: Record<string, unknown>;
  clientUpdatedAt?: number;
}

interface PushResult {
  opId: string;
  status: 'applied' | 'skipped' | 'duplicate' | 'rejected';
  reason?: string;
}

interface ExistingStoreRow {
  store_id: string;
  updated_at?: number;
}

interface ExistingTransactionRow {
  id: string;
  store_id: string;
  status: string;
  total: number;
  paid: number;
  updated_at: number;
}

interface PullCursor {
  /** Index inside SYNCED_TABLES. */
  t: number;
  /** Last seen server_updated_at on table `t`. */
  s: number;
  /** Last seen primary key expression string on table `t`. */
  k: string;
  /** Highest server_updated_at seen across the current pagination sweep. */
  max: number;
}

let lastServerTs = 0;

/** Strictly increasing server timestamp for clock-skew-safe cursor pulls. */
function nextServerTimestamp(): number {
  const now = Date.now();
  lastServerTs = now > lastServerTs ? now : lastServerTs + 1;
  return lastServerTs;
}

function getMaxBatchSize(raw: string | undefined): number {
  const parsed = Number.parseInt(raw ?? '', 10);
  if (!Number.isFinite(parsed) || parsed <= 0) {
    return DEFAULT_MAX_BATCH_SIZE;
  }
  return Math.min(parsed, HARD_MAX_BATCH_SIZE);
}

function isRecord(value: unknown): value is Record<string, unknown> {
  return value !== null && typeof value === 'object' && !Array.isArray(value);
}

function toStringVal(value: unknown, fallback = ''): string {
  if (typeof value === 'string') return value;
  if (typeof value === 'number' || typeof value === 'boolean') {
    return String(value);
  }
  return fallback;
}

function toNonEmptyString(value: unknown, fallback: string): string {
  if (typeof value === 'string') {
    const trimmed = value.trim();
    if (trimmed.length > 0) return trimmed;
  }
  return fallback;
}

function toNullableString(value: unknown): string | null {
  if (value === null || value === undefined) return null;
  if (typeof value === 'string') {
    return value.length === 0 ? null : value;
  }
  return String(value);
}

function toNumber(value: unknown, fallback = 0): number {
  if (typeof value === 'number' && Number.isFinite(value)) return value;
  if (typeof value === 'string') {
    const parsed = Number(value);
    if (Number.isFinite(parsed)) return parsed;
  }
  return fallback;
}

function toInt(value: unknown, fallback = 0): number {
  return Math.trunc(toNumber(value, fallback));
}

function toNullableInt(value: unknown): number | null {
  if (value === null || value === undefined || value === '') return null;
  if (typeof value === 'number' && Number.isFinite(value)) {
    return Math.trunc(value);
  }
  if (typeof value === 'string') {
    const parsed = Number(value);
    if (Number.isFinite(parsed)) return Math.trunc(parsed);
  }
  return null;
}

function toBoolInt(value: unknown, fallback: 0 | 1 = 0): 0 | 1 {
  if (typeof value === 'boolean') return value ? 1 : 0;
  if (typeof value === 'number') return value !== 0 ? 1 : 0;
  if (typeof value === 'string') {
    const normalized = value.trim().toLowerCase();
    if (normalized === 'true' || normalized === '1' || normalized === 'yes') {
      return 1;
    }
    if (normalized === 'false' || normalized === '0' || normalized === 'no') {
      return 0;
    }
  }
  return fallback;
}

function parseJsonString(value: unknown, fallback = '[]'): string {
  if (typeof value === 'string') return value;
  if (value === null || value === undefined) return fallback;
  try {
    return JSON.stringify(value);
  } catch {
    return fallback;
  }
}

function validationError(c: Context<AppEnv>, message: string) {
  return c.json({ error: 'VALIDATION_ERROR', message }, 400);
}

async function readJsonObject(
  c: Context<AppEnv>,
): Promise<Record<string, unknown> | null> {
  try {
    const body = (await c.req.json()) as unknown;
    return isRecord(body) ? body : null;
  } catch {
    return null;
  }
}

function parsePushOperation(raw: unknown): {
  op?: PushOperationInput;
  opId: string;
} {
  const opId =
    isRecord(raw) && typeof raw.opId === 'string' ? raw.opId.trim() : '';
  if (!isRecord(raw)) return { opId };

  const entityType =
    typeof raw.entityType === 'string' ? raw.entityType.trim() : '';
  const entityId = typeof raw.entityId === 'string' ? raw.entityId.trim() : '';
  const operation =
    typeof raw.operation === 'string' ? raw.operation.trim().toUpperCase() : '';
  const payload = raw.payload;

  if (
    !opId ||
    opId.length > 128 ||
    !SYNCED_TABLE_SET.has(entityType) ||
    !entityId ||
    entityId.length > 256 ||
    !ALLOWED_OPERATIONS.has(operation as SyncOperation) ||
    !isRecord(payload)
  ) {
    return { opId };
  }

  const clientUpdatedAt =
    raw.clientUpdatedAt !== undefined ? toNullableInt(raw.clientUpdatedAt) : null;

  return {
    opId,
    op: {
      opId,
      entityType: entityType as SyncEntityType,
      entityId,
      operation: operation as SyncOperation,
      payload,
      clientUpdatedAt: clientUpdatedAt ?? undefined,
    },
  };
}

function parseDiscountProductKeys(
  entityId: string,
  payload: Record<string, unknown>,
): { discountId: string; productId: string } | null {
  let discountId = toStringVal(payload.discount_id).trim();
  let productId = toStringVal(payload.product_id).trim();
  if ((!discountId || !productId) && entityId.includes(':')) {
    const sepIndex = entityId.indexOf(':');
    if (!discountId) discountId = entityId.slice(0, sepIndex).trim();
    if (!productId) productId = entityId.slice(sepIndex + 1).trim();
  }
  if (!discountId || !productId) return null;
  return { discountId, productId };
}

function encodeCursor(cursor: PullCursor): string {
  return bytesToBase64Url(encoder.encode(JSON.stringify(cursor)));
}

function decodeCursor(raw: string): PullCursor | null {
  try {
    const parsed = JSON.parse(
      decoder.decode(base64UrlToBytes(raw)),
    ) as Partial<PullCursor>;
    if (
      typeof parsed.t !== 'number' ||
      !Number.isInteger(parsed.t) ||
      parsed.t < 0 ||
      parsed.t >= SYNCED_TABLES.length ||
      typeof parsed.s !== 'number' ||
      !Number.isFinite(parsed.s) ||
      parsed.s < 0 ||
      typeof parsed.k !== 'string' ||
      typeof parsed.max !== 'number' ||
      !Number.isFinite(parsed.max) ||
      parsed.max < 0
    ) {
      return null;
    }
    return {
      t: parsed.t,
      s: Math.trunc(parsed.s),
      k: parsed.k,
      max: Math.trunc(parsed.max),
    };
  } catch {
    return null;
  }
}

function pkExpressionForTable(table: SyncEntityType): string {
  if (table === 'app_settings') return 'key';
  if (table === 'discount_products') return "discount_id || ':' || product_id";
  return 'id';
}

async function recordProcessedOp(
  db: D1Database,
  auth: AuthContext,
  op: PushOperationInput,
  serverTime: number,
): Promise<void> {
  await db
    .prepare(
      `INSERT OR IGNORE INTO sync_processed_ops
        (op_id, store_id, device_id, entity_type, entity_id, processed_at)
       VALUES (?, ?, ?, ?, ?, ?)`,
    )
    .bind(
      op.opId,
      auth.storeId,
      auth.deviceId,
      op.entityType,
      op.entityId,
      serverTime,
    )
    .run();
}

async function findExistingById(
  db: D1Database,
  table: SyncEntityType,
  id: string,
  includeUpdatedAt: boolean,
): Promise<ExistingStoreRow | null> {
  const columns = includeUpdatedAt ? 'store_id, updated_at' : 'store_id';
  return db
    .prepare(`SELECT ${columns} FROM ${table} WHERE id = ?`)
    .bind(id)
    .first<ExistingStoreRow>();
}

async function existsInStore(
  db: D1Database,
  table: 'products' | 'product_variants' | 'discounts' | 'transactions',
  id: string,
  storeId: string,
): Promise<boolean> {
  const row = await db
    .prepare(`SELECT id FROM ${table} WHERE id = ? AND store_id = ?`)
    .bind(id, storeId)
    .first<{ id: string }>();
  return row !== null;
}

async function applySoftDeleteById(
  db: D1Database,
  table: SyncEntityType,
  id: string,
  auth: AuthContext,
  payload: Record<string, unknown>,
  incomingUpdatedAt: number,
  deviceId: string,
  serverTime: number,
): Promise<PushResult & { shouldRecord: boolean; opId: string }> {
  const existing = await findExistingById(db, table, id, true);
  if (!existing) {
    return { opId: '', status: 'skipped', reason: 'NOT_FOUND', shouldRecord: true };
  }
  if (existing.store_id !== auth.storeId) {
    return {
      opId: '',
      status: 'rejected',
      reason: 'FORBIDDEN_ENTITY',
      shouldRecord: false,
    };
  }
  if (
    typeof existing.updated_at === 'number' &&
    incomingUpdatedAt < existing.updated_at
  ) {
    return {
      opId: '',
      status: 'skipped',
      reason: 'STALE_LWW',
      shouldRecord: true,
    };
  }
  const deletedAt = toNullableInt(payload.deleted_at) ?? incomingUpdatedAt;
  await db
    .prepare(
      `UPDATE ${table}
          SET deleted_at = ?, updated_at = ?, server_updated_at = ?, device_id = ?
        WHERE id = ? AND store_id = ?`,
    )
    .bind(deletedAt, incomingUpdatedAt, serverTime, deviceId, id, auth.storeId)
    .run();
  return { opId: '', status: 'applied', shouldRecord: true };
}

type OpOutcome = {
  status: 'applied' | 'skipped' | 'rejected';
  reason?: string;
  shouldRecord: boolean;
};

async function applyLwwOperation(
  db: D1Database,
  auth: AuthContext,
  op: PushOperationInput,
  serverTime: number,
): Promise<OpOutcome> {
  const { entityType, entityId, operation, payload } = op;
  const incomingUpdatedAt = toInt(
    payload.updated_at ?? op.clientUpdatedAt,
    serverTime,
  );
  const deviceId = toNonEmptyString(payload.device_id, auth.deviceId);
  const deletedAt = toNullableInt(payload.deleted_at);

  // Composite-key table: app_settings (store_id, key)
  if (entityType === 'app_settings') {
    const key = toNonEmptyString(payload.key, entityId);
    const existing = await db
      .prepare(
        'SELECT updated_at FROM app_settings WHERE store_id = ? AND key = ?',
      )
      .bind(auth.storeId, key)
      .first<{ updated_at: number }>();

    if (existing && incomingUpdatedAt < existing.updated_at) {
      return { status: 'skipped', reason: 'STALE_LWW', shouldRecord: true };
    }

    if (operation === 'DELETE') {
      if (!existing) {
        return { status: 'skipped', reason: 'NOT_FOUND', shouldRecord: true };
      }
      await db
        .prepare(
          `UPDATE app_settings
              SET deleted_at = ?, updated_at = ?, server_updated_at = ?, device_id = ?
            WHERE store_id = ? AND key = ?`,
        )
        .bind(
          deletedAt ?? incomingUpdatedAt,
          incomingUpdatedAt,
          serverTime,
          deviceId,
          auth.storeId,
          key,
        )
        .run();
      return { status: 'applied', shouldRecord: true };
    }

    if (operation !== 'UPSERT' && operation !== 'INSERT') {
      return { status: 'rejected', reason: 'INVALID_OP', shouldRecord: false };
    }

    const value = toStringVal(payload.value);
    if (existing) {
      await db
        .prepare(
          `UPDATE app_settings
              SET value = ?, updated_at = ?, server_updated_at = ?, deleted_at = ?, device_id = ?
            WHERE store_id = ? AND key = ?`,
        )
        .bind(
          value,
          incomingUpdatedAt,
          serverTime,
          deletedAt,
          deviceId,
          auth.storeId,
          key,
        )
        .run();
    } else {
      await db
        .prepare(
          `INSERT INTO app_settings
            (store_id, key, value, updated_at, server_updated_at, deleted_at, device_id)
           VALUES (?, ?, ?, ?, ?, ?, ?)`,
        )
        .bind(
          auth.storeId,
          key,
          value,
          incomingUpdatedAt,
          serverTime,
          deletedAt,
          deviceId,
        )
        .run();
    }
    return { status: 'applied', shouldRecord: true };
  }

  // Composite-key table: discount_products (store_id, discount_id, product_id)
  if (entityType === 'discount_products') {
    const keys = parseDiscountProductKeys(entityId, payload);
    if (!keys) {
      return { status: 'rejected', reason: 'INVALID_OP', shouldRecord: false };
    }
    const existing = await db
      .prepare(
        `SELECT updated_at FROM discount_products
          WHERE store_id = ? AND discount_id = ? AND product_id = ?`,
      )
      .bind(auth.storeId, keys.discountId, keys.productId)
      .first<{ updated_at: number }>();

    if (existing && incomingUpdatedAt < existing.updated_at) {
      return { status: 'skipped', reason: 'STALE_LWW', shouldRecord: true };
    }

    if (operation === 'DELETE') {
      if (!existing) {
        return { status: 'skipped', reason: 'NOT_FOUND', shouldRecord: true };
      }
      await db
        .prepare(
          `UPDATE discount_products
              SET deleted_at = ?, updated_at = ?, server_updated_at = ?, device_id = ?
            WHERE store_id = ? AND discount_id = ? AND product_id = ?`,
        )
        .bind(
          deletedAt ?? incomingUpdatedAt,
          incomingUpdatedAt,
          serverTime,
          deviceId,
          auth.storeId,
          keys.discountId,
          keys.productId,
        )
        .run();
      return { status: 'applied', shouldRecord: true };
    }

    if (operation !== 'UPSERT' && operation !== 'INSERT') {
      return { status: 'rejected', reason: 'INVALID_OP', shouldRecord: false };
    }

    const [hasDiscount, hasProduct] = await Promise.all([
      existsInStore(db, 'discounts', keys.discountId, auth.storeId),
      existsInStore(db, 'products', keys.productId, auth.storeId),
    ]);
    if (!hasDiscount || !hasProduct) {
      return {
        status: 'rejected',
        reason: 'PARENT_NOT_FOUND',
        shouldRecord: false,
      };
    }

    if (existing) {
      await db
        .prepare(
          `UPDATE discount_products
              SET updated_at = ?, server_updated_at = ?, deleted_at = ?, device_id = ?
            WHERE store_id = ? AND discount_id = ? AND product_id = ?`,
        )
        .bind(
          incomingUpdatedAt,
          serverTime,
          deletedAt,
          deviceId,
          auth.storeId,
          keys.discountId,
          keys.productId,
        )
        .run();
    } else {
      await db
        .prepare(
          `INSERT INTO discount_products
            (store_id, discount_id, product_id, updated_at, server_updated_at, deleted_at, device_id)
           VALUES (?, ?, ?, ?, ?, ?, ?)`,
        )
        .bind(
          auth.storeId,
          keys.discountId,
          keys.productId,
          incomingUpdatedAt,
          serverTime,
          deletedAt,
          deviceId,
        )
        .run();
    }
    return { status: 'applied', shouldRecord: true };
  }

  // All remaining LWW tables are keyed by `id`.
  if (operation === 'DELETE') {
    const res = await applySoftDeleteById(
      db,
      entityType,
      entityId,
      auth,
      payload,
      incomingUpdatedAt,
      deviceId,
      serverTime,
    );
    return {
      status: res.status === 'duplicate' ? 'skipped' : res.status,
      reason: res.reason,
      shouldRecord: res.shouldRecord,
    };
  }

  const existing = await findExistingById(db, entityType, entityId, true);
  if (existing && existing.store_id !== auth.storeId) {
    return {
      status: 'rejected',
      reason: 'FORBIDDEN_ENTITY',
      shouldRecord: false,
    };
  }
  if (
    existing &&
    typeof existing.updated_at === 'number' &&
    incomingUpdatedAt < existing.updated_at
  ) {
    return { status: 'skipped', reason: 'STALE_LWW', shouldRecord: true };
  }

  if (operation === 'REORDER') {
    if (entityType !== 'categories') {
      return { status: 'rejected', reason: 'INVALID_OP', shouldRecord: false };
    }
    if (!existing) {
      return { status: 'skipped', reason: 'NOT_FOUND', shouldRecord: true };
    }
    await db
      .prepare(
        `UPDATE categories
            SET sort_order = ?, updated_at = ?, server_updated_at = ?, device_id = ?
          WHERE id = ? AND store_id = ?`,
      )
      .bind(
        toInt(payload.sort_order, 0),
        incomingUpdatedAt,
        serverTime,
        deviceId,
        entityId,
        auth.storeId,
      )
      .run();
    return { status: 'applied', shouldRecord: true };
  }

  if (operation !== 'UPSERT' && operation !== 'INSERT') {
    return { status: 'rejected', reason: 'INVALID_OP', shouldRecord: false };
  }

  switch (entityType) {
    case 'categories': {
      const name = toStringVal(payload.name);
      const colorValue = toInt(payload.color_value, 0);
      const sortOrder = toInt(payload.sort_order, 0);
      if (existing) {
        await db
          .prepare(
            `UPDATE categories
                SET name = ?, color_value = ?, sort_order = ?,
                    updated_at = ?, server_updated_at = ?, deleted_at = ?, device_id = ?
              WHERE id = ? AND store_id = ?`,
          )
          .bind(
            name,
            colorValue,
            sortOrder,
            incomingUpdatedAt,
            serverTime,
            deletedAt,
            deviceId,
            entityId,
            auth.storeId,
          )
          .run();
      } else {
        await db
          .prepare(
            `INSERT INTO categories
              (id, store_id, name, color_value, sort_order, updated_at, server_updated_at, deleted_at, device_id)
             VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)`,
          )
          .bind(
            entityId,
            auth.storeId,
            name,
            colorValue,
            sortOrder,
            incomingUpdatedAt,
            serverTime,
            deletedAt,
            deviceId,
          )
          .run();
      }
      return { status: 'applied', shouldRecord: true };
    }

    case 'units': {
      const name = toStringVal(payload.name);
      const isFraction = toBoolInt(payload.is_fraction, 0);
      if (existing) {
        await db
          .prepare(
            `UPDATE units
                SET name = ?, is_fraction = ?,
                    updated_at = ?, server_updated_at = ?, deleted_at = ?, device_id = ?
              WHERE id = ? AND store_id = ?`,
          )
          .bind(
            name,
            isFraction,
            incomingUpdatedAt,
            serverTime,
            deletedAt,
            deviceId,
            entityId,
            auth.storeId,
          )
          .run();
      } else {
        await db
          .prepare(
            `INSERT INTO units
              (id, store_id, name, is_fraction, updated_at, server_updated_at, deleted_at, device_id)
             VALUES (?, ?, ?, ?, ?, ?, ?, ?)`,
          )
          .bind(
            entityId,
            auth.storeId,
            name,
            isFraction,
            incomingUpdatedAt,
            serverTime,
            deletedAt,
            deviceId,
          )
          .run();
      }
      return { status: 'applied', shouldRecord: true };
    }

    case 'payment_methods': {
      const name = toStringVal(payload.name);
      const isDefault = toBoolInt(payload.is_default, 0);
      if (existing) {
        await db
          .prepare(
            `UPDATE payment_methods
                SET name = ?, is_default = ?,
                    updated_at = ?, server_updated_at = ?, deleted_at = ?, device_id = ?
              WHERE id = ? AND store_id = ?`,
          )
          .bind(
            name,
            isDefault,
            incomingUpdatedAt,
            serverTime,
            deletedAt,
            deviceId,
            entityId,
            auth.storeId,
          )
          .run();
      } else {
        await db
          .prepare(
            `INSERT INTO payment_methods
              (id, store_id, name, is_default, updated_at, server_updated_at, deleted_at, device_id)
             VALUES (?, ?, ?, ?, ?, ?, ?, ?)`,
          )
          .bind(
            entityId,
            auth.storeId,
            name,
            isDefault,
            incomingUpdatedAt,
            serverTime,
            deletedAt,
            deviceId,
          )
          .run();
      }
      return { status: 'applied', shouldRecord: true };
    }

    case 'products': {
      const name = toStringVal(payload.name);
      const sku = toNullableString(payload.sku);
      const barcode = toNullableString(payload.barcode);
      const categoryId = toNullableString(payload.category_id);
      const salesPrice = toNumber(payload.sales_price, 0);
      const productCost = toNumber(payload.product_cost, 0);
      const warningLimit = toNumber(payload.warning_limit, 0);
      const unit = toNonEmptyString(payload.unit, 'pcs');
      const isFeatured = toBoolInt(payload.is_featured, 0);
      const unlimited = toBoolInt(payload.unlimited, 1);
      const hasVariants = toBoolInt(payload.has_variants, 0);
      const wholesaleEnabled = toBoolInt(payload.wholesale_enabled, 0);
      const imageKey = toNullableString(payload.image_key);

      if (existing) {
        // Penting: jangan menimpa kolom `stock` saat update metadata produk;
        // perubahan stok setelah pembuatan wajib lewat `stock_movements`.
        await db
          .prepare(
            `UPDATE products
                SET name = ?, sku = ?, barcode = ?, category_id = ?,
                    sales_price = ?, product_cost = ?, warning_limit = ?,
                    unit = ?, is_featured = ?, unlimited = ?, has_variants = ?,
                    wholesale_enabled = ?, image_key = ?,
                    updated_at = ?, server_updated_at = ?, deleted_at = ?, device_id = ?
              WHERE id = ? AND store_id = ?`,
          )
          .bind(
            name,
            sku,
            barcode,
            categoryId,
            salesPrice,
            productCost,
            warningLimit,
            unit,
            isFeatured,
            unlimited,
            hasVariants,
            wholesaleEnabled,
            imageKey,
            incomingUpdatedAt,
            serverTime,
            deletedAt,
            deviceId,
            entityId,
            auth.storeId,
          )
          .run();
      } else {
        const initialStock = toNumber(payload.stock, 0);
        await db
          .prepare(
            `INSERT INTO products
              (id, store_id, name, sku, barcode, category_id, sales_price, product_cost,
               stock, warning_limit, unit, is_featured, unlimited, has_variants,
               wholesale_enabled, image_key, updated_at, server_updated_at, deleted_at, device_id)
             VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`,
          )
          .bind(
            entityId,
            auth.storeId,
            name,
            sku,
            barcode,
            categoryId,
            salesPrice,
            productCost,
            initialStock,
            warningLimit,
            unit,
            isFeatured,
            unlimited,
            hasVariants,
            wholesaleEnabled,
            imageKey,
            incomingUpdatedAt,
            serverTime,
            deletedAt,
            deviceId,
          )
          .run();
      }
      return { status: 'applied', shouldRecord: true };
    }

    case 'product_variants': {
      const parentProductId = toStringVal(payload.parent_product_id).trim();
      if (
        !parentProductId ||
        !(await existsInStore(db, 'products', parentProductId, auth.storeId))
      ) {
        return {
          status: 'rejected',
          reason: 'PARENT_NOT_FOUND',
          shouldRecord: false,
        };
      }
      const parentSku = toNullableString(payload.parent_sku);
      const name = toStringVal(payload.name);
      const sku = toNullableString(payload.sku);
      const barcode = toNullableString(payload.barcode);
      const salesPrice = toNumber(payload.sales_price, 0);
      const productCost = toNumber(payload.product_cost, 0);
      const warningLimit = toNumber(payload.warning_limit, 0);
      const unit = toNonEmptyString(payload.unit, 'pcs');
      const unlimited = toBoolInt(payload.unlimited, 1);
      const imageKey = toNullableString(payload.image_key);

      if (existing) {
        // Penting: jangan menimpa kolom `stock` varian saat update metadata.
        await db
          .prepare(
            `UPDATE product_variants
                SET parent_product_id = ?, parent_sku = ?, name = ?, sku = ?,
                    barcode = ?, sales_price = ?, product_cost = ?, warning_limit = ?,
                    unit = ?, unlimited = ?, image_key = ?,
                    updated_at = ?, server_updated_at = ?, deleted_at = ?, device_id = ?
              WHERE id = ? AND store_id = ?`,
          )
          .bind(
            parentProductId,
            parentSku,
            name,
            sku,
            barcode,
            salesPrice,
            productCost,
            warningLimit,
            unit,
            unlimited,
            imageKey,
            incomingUpdatedAt,
            serverTime,
            deletedAt,
            deviceId,
            entityId,
            auth.storeId,
          )
          .run();
      } else {
        const initialStock = toNumber(payload.stock, 0);
        await db
          .prepare(
            `INSERT INTO product_variants
              (id, store_id, parent_product_id, parent_sku, name, sku, barcode,
               sales_price, product_cost, stock, warning_limit, unit, unlimited,
               image_key, updated_at, server_updated_at, deleted_at, device_id)
             VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`,
          )
          .bind(
            entityId,
            auth.storeId,
            parentProductId,
            parentSku,
            name,
            sku,
            barcode,
            salesPrice,
            productCost,
            initialStock,
            warningLimit,
            unit,
            unlimited,
            imageKey,
            incomingUpdatedAt,
            serverTime,
            deletedAt,
            deviceId,
          )
          .run();
      }
      return { status: 'applied', shouldRecord: true };
    }

    case 'product_wholesales': {
      const productId = toNullableString(payload.product_id);
      const variantId = toNullableString(payload.variant_id);
      if (
        productId &&
        !(await existsInStore(db, 'products', productId, auth.storeId))
      ) {
        return {
          status: 'rejected',
          reason: 'PARENT_NOT_FOUND',
          shouldRecord: false,
        };
      }
      if (
        variantId &&
        !(await existsInStore(db, 'product_variants', variantId, auth.storeId))
      ) {
        return {
          status: 'rejected',
          reason: 'PARENT_NOT_FOUND',
          shouldRecord: false,
        };
      }
      const parentSku = toNullableString(payload.parent_sku);
      const minimumQty = toNumber(payload.minimum_qty, 0);
      const salesPrice = toNumber(payload.sales_price, 0);

      if (existing) {
        await db
          .prepare(
            `UPDATE product_wholesales
                SET product_id = ?, variant_id = ?, parent_sku = ?,
                    minimum_qty = ?, sales_price = ?,
                    updated_at = ?, server_updated_at = ?, deleted_at = ?, device_id = ?
              WHERE id = ? AND store_id = ?`,
          )
          .bind(
            productId,
            variantId,
            parentSku,
            minimumQty,
            salesPrice,
            incomingUpdatedAt,
            serverTime,
            deletedAt,
            deviceId,
            entityId,
            auth.storeId,
          )
          .run();
      } else {
        await db
          .prepare(
            `INSERT INTO product_wholesales
              (id, store_id, product_id, variant_id, parent_sku, minimum_qty,
               sales_price, updated_at, server_updated_at, deleted_at, device_id)
             VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`,
          )
          .bind(
            entityId,
            auth.storeId,
            productId,
            variantId,
            parentSku,
            minimumQty,
            salesPrice,
            incomingUpdatedAt,
            serverTime,
            deletedAt,
            deviceId,
          )
          .run();
      }
      return { status: 'applied', shouldRecord: true };
    }

    case 'product_options': {
      const productId = toStringVal(payload.product_id).trim();
      if (
        !productId ||
        !(await existsInStore(db, 'products', productId, auth.storeId))
      ) {
        return {
          status: 'rejected',
          reason: 'PARENT_NOT_FOUND',
          shouldRecord: false,
        };
      }
      const parentSku = toNullableString(payload.parent_sku);
      const title = toNonEmptyString(payload.title, 'Pilihan');
      const name = toStringVal(payload.name);
      const salesPrice = toNumber(payload.sales_price, 0);
      const productCost = toNumber(payload.product_cost, 0);

      if (existing) {
        await db
          .prepare(
            `UPDATE product_options
                SET product_id = ?, parent_sku = ?, title = ?, name = ?,
                    sales_price = ?, product_cost = ?,
                    updated_at = ?, server_updated_at = ?, deleted_at = ?, device_id = ?
              WHERE id = ? AND store_id = ?`,
          )
          .bind(
            productId,
            parentSku,
            title,
            name,
            salesPrice,
            productCost,
            incomingUpdatedAt,
            serverTime,
            deletedAt,
            deviceId,
            entityId,
            auth.storeId,
          )
          .run();
      } else {
        await db
          .prepare(
            `INSERT INTO product_options
              (id, store_id, product_id, parent_sku, title, name, sales_price,
               product_cost, updated_at, server_updated_at, deleted_at, device_id)
             VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`,
          )
          .bind(
            entityId,
            auth.storeId,
            productId,
            parentSku,
            title,
            name,
            salesPrice,
            productCost,
            incomingUpdatedAt,
            serverTime,
            deletedAt,
            deviceId,
          )
          .run();
      }
      return { status: 'applied', shouldRecord: true };
    }

    case 'customers': {
      const name = toStringVal(payload.name);
      const phone = toStringVal(payload.phone);
      const barcode = toStringVal(payload.barcode);
      const email = toStringVal(payload.email);
      const address = toStringVal(payload.address);
      if (existing) {
        await db
          .prepare(
            `UPDATE customers
                SET name = ?, phone = ?, barcode = ?, email = ?, address = ?,
                    updated_at = ?, server_updated_at = ?, deleted_at = ?, device_id = ?
              WHERE id = ? AND store_id = ?`,
          )
          .bind(
            name,
            phone,
            barcode,
            email,
            address,
            incomingUpdatedAt,
            serverTime,
            deletedAt,
            deviceId,
            entityId,
            auth.storeId,
          )
          .run();
      } else {
        await db
          .prepare(
            `INSERT INTO customers
              (id, store_id, name, phone, barcode, email, address, updated_at, server_updated_at, deleted_at, device_id)
             VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`,
          )
          .bind(
            entityId,
            auth.storeId,
            name,
            phone,
            barcode,
            email,
            address,
            incomingUpdatedAt,
            serverTime,
            deletedAt,
            deviceId,
          )
          .run();
      }
      return { status: 'applied', shouldRecord: true };
    }

    case 'discounts': {
      const name = toStringVal(payload.name);
      const promoCode = toStringVal(payload.promo_code);
      const description = toStringVal(payload.description);
      const isPercent = toBoolInt(payload.is_percent, 0);
      const value = toNumber(payload.value, 0);
      const restrictToProducts = toBoolInt(payload.restrict_to_products, 0);

      if (existing) {
        await db
          .prepare(
            `UPDATE discounts
                SET name = ?, promo_code = ?, description = ?, is_percent = ?,
                    value = ?, restrict_to_products = ?,
                    updated_at = ?, server_updated_at = ?, deleted_at = ?, device_id = ?
              WHERE id = ? AND store_id = ?`,
          )
          .bind(
            name,
            promoCode,
            description,
            isPercent,
            value,
            restrictToProducts,
            incomingUpdatedAt,
            serverTime,
            deletedAt,
            deviceId,
            entityId,
            auth.storeId,
          )
          .run();
      } else {
        await db
          .prepare(
            `INSERT INTO discounts
              (id, store_id, name, promo_code, description, is_percent, value,
               restrict_to_products, updated_at, server_updated_at, deleted_at, device_id)
             VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`,
          )
          .bind(
            entityId,
            auth.storeId,
            name,
            promoCode,
            description,
            isPercent,
            value,
            restrictToProducts,
            incomingUpdatedAt,
            serverTime,
            deletedAt,
            deviceId,
          )
          .run();
      }

      // Sinkronisasi praktis bila payload diskon menyertakan `product_ids`.
      if (Array.isArray(payload.product_ids)) {
        const desiredIds = new Set<string>();
        for (const rawProductId of payload.product_ids) {
          if (typeof rawProductId !== 'string') continue;
          const pid = rawProductId.trim();
          if (!pid) continue;
          if (await existsInStore(db, 'products', pid, auth.storeId)) {
            desiredIds.add(pid);
          }
        }

        const currentLinks = await db
          .prepare(
            `SELECT product_id, deleted_at FROM discount_products
              WHERE store_id = ? AND discount_id = ?`,
          )
          .bind(auth.storeId, entityId)
          .all<{ product_id: string; deleted_at: number | null }>();
        const existingMap = new Map<string, number | null>(
          (currentLinks.results ?? []).map((row) => [
            row.product_id,
            row.deleted_at,
          ]),
        );

        const statements: D1PreparedStatement[] = [];
        for (const pid of desiredIds) {
          if (existingMap.has(pid)) {
            statements.push(
              db
                .prepare(
                  `UPDATE discount_products
                      SET updated_at = ?, server_updated_at = ?, deleted_at = NULL, device_id = ?
                    WHERE store_id = ? AND discount_id = ? AND product_id = ?`,
                )
                .bind(
                  incomingUpdatedAt,
                  serverTime,
                  deviceId,
                  auth.storeId,
                  entityId,
                  pid,
                ),
            );
          } else {
            statements.push(
              db
                .prepare(
                  `INSERT INTO discount_products
                    (store_id, discount_id, product_id, updated_at, server_updated_at, deleted_at, device_id)
                   VALUES (?, ?, ?, ?, ?, NULL, ?)`,
                )
                .bind(
                  auth.storeId,
                  entityId,
                  pid,
                  incomingUpdatedAt,
                  serverTime,
                  deviceId,
                ),
            );
          }
        }

        for (const [pid, existingDeletedAt] of existingMap.entries()) {
          if (!desiredIds.has(pid) && existingDeletedAt === null) {
            statements.push(
              db
                .prepare(
                  `UPDATE discount_products
                      SET updated_at = ?, server_updated_at = ?, deleted_at = ?, device_id = ?
                    WHERE store_id = ? AND discount_id = ? AND product_id = ?`,
                )
                .bind(
                  incomingUpdatedAt,
                  serverTime,
                  incomingUpdatedAt,
                  deviceId,
                  auth.storeId,
                  entityId,
                  pid,
                ),
            );
          }
        }

        if (statements.length > 0) {
          await db.batch(statements);
        }
      }

      return { status: 'applied', shouldRecord: true };
    }

    default:
      return { status: 'rejected', reason: 'INVALID_OP', shouldRecord: false };
  }
}

async function applyTransactionOperation(
  db: D1Database,
  auth: AuthContext,
  op: PushOperationInput,
  serverTime: number,
): Promise<OpOutcome> {
  const { entityId, operation, payload } = op;
  const incomingUpdatedAt = toInt(
    payload.updated_at ?? op.clientUpdatedAt,
    serverTime,
  );
  const deviceId = toNonEmptyString(payload.device_id, auth.deviceId);
  const existing = await db
    .prepare(
      `SELECT id, store_id, status, total, paid, updated_at
         FROM transactions
        WHERE id = ?`,
    )
    .bind(entityId)
    .first<ExistingTransactionRow>();

  if (existing && existing.store_id !== auth.storeId) {
    return {
      status: 'rejected',
      reason: 'FORBIDDEN_ENTITY',
      shouldRecord: false,
    };
  }

  if (operation === 'CANCEL') {
    if (!existing) {
      return { status: 'rejected', reason: 'NOT_FOUND', shouldRecord: false };
    }
    if (incomingUpdatedAt < existing.updated_at) {
      return { status: 'skipped', reason: 'STALE_LWW', shouldRecord: true };
    }
    if (typeof payload.note === 'string') {
      await db
        .prepare(
          `UPDATE transactions
              SET status = 'DIBATALKAN', note = ?, updated_at = ?, server_updated_at = ?, device_id = ?
            WHERE id = ? AND store_id = ?`,
        )
        .bind(
          payload.note,
          incomingUpdatedAt,
          serverTime,
          deviceId,
          entityId,
          auth.storeId,
        )
        .run();
    } else {
      await db
        .prepare(
          `UPDATE transactions
              SET status = 'DIBATALKAN', updated_at = ?, server_updated_at = ?, device_id = ?
            WHERE id = ? AND store_id = ?`,
        )
        .bind(incomingUpdatedAt, serverTime, deviceId, entityId, auth.storeId)
        .run();
    }
    return { status: 'applied', shouldRecord: true };
  }

  if (operation === 'UPDATE_NOTE') {
    if (!existing) {
      return { status: 'rejected', reason: 'NOT_FOUND', shouldRecord: false };
    }
    if (incomingUpdatedAt < existing.updated_at) {
      return { status: 'skipped', reason: 'STALE_LWW', shouldRecord: true };
    }
    await db
      .prepare(
        `UPDATE transactions
            SET note = ?, updated_at = ?, server_updated_at = ?, device_id = ?
          WHERE id = ? AND store_id = ?`,
      )
      .bind(
        toStringVal(payload.note),
        incomingUpdatedAt,
        serverTime,
        deviceId,
        entityId,
        auth.storeId,
      )
      .run();
    return { status: 'applied', shouldRecord: true };
  }

  if (operation === 'DELETE') {
    const res = await applySoftDeleteById(
      db,
      'transactions',
      entityId,
      auth,
      payload,
      incomingUpdatedAt,
      deviceId,
      serverTime,
    );
    return {
      status: res.status === 'duplicate' ? 'skipped' : res.status,
      reason: res.reason,
      shouldRecord: res.shouldRecord,
    };
  }

  if (operation === 'INSERT') {
    if (existing) {
      return {
        status: 'skipped',
        reason: 'ALREADY_EXISTS',
        shouldRecord: true,
      };
    }
  } else if (operation === 'UPSERT') {
    if (existing) {
      if (incomingUpdatedAt < existing.updated_at) {
        return { status: 'skipped', reason: 'STALE_LWW', shouldRecord: true };
      }
      const nextStatus = toNonEmptyString(payload.status, existing.status);
      const nextPaid =
        payload.paid !== undefined ? toNumber(payload.paid, existing.paid) : existing.paid;
      const nextChange =
        payload.change_amount !== undefined
          ? toNumber(payload.change_amount, 0)
          : Math.max(0, nextPaid - existing.total);
      const nextNote =
        typeof payload.note === 'string' ? payload.note : undefined;
      const deletedAt = toNullableInt(payload.deleted_at);

      if (nextNote !== undefined) {
        await db
          .prepare(
            `UPDATE transactions
                SET status = ?, paid = ?, change_amount = ?, note = ?,
                    updated_at = ?, server_updated_at = ?, deleted_at = ?, device_id = ?
              WHERE id = ? AND store_id = ?`,
          )
          .bind(
            nextStatus,
            nextPaid,
            nextChange,
            nextNote,
            incomingUpdatedAt,
            serverTime,
            deletedAt,
            deviceId,
            entityId,
            auth.storeId,
          )
          .run();
      } else {
        await db
          .prepare(
            `UPDATE transactions
                SET status = ?, paid = ?, change_amount = ?,
                    updated_at = ?, server_updated_at = ?, deleted_at = ?, device_id = ?
              WHERE id = ? AND store_id = ?`,
          )
          .bind(
            nextStatus,
            nextPaid,
            nextChange,
            incomingUpdatedAt,
            serverTime,
            deletedAt,
            deviceId,
            entityId,
            auth.storeId,
          )
          .run();
      }
      return { status: 'applied', shouldRecord: true };
    }
  } else {
    return { status: 'rejected', reason: 'INVALID_OP', shouldRecord: false };
  }

  const createdAt = toInt(payload.created_at, incomingUpdatedAt);
  const total = toNumber(payload.total, 0);
  const paid = toNumber(payload.paid, 0);
  const changeAmount =
    payload.change_amount !== undefined
      ? toNumber(payload.change_amount, 0)
      : Math.max(0, paid - total);
  await db
    .prepare(
      `INSERT INTO transactions
        (id, store_id, invoice, type, status, subtotal, discount_amount,
         shipping_fee, service_fee, tax_amount, total, total_cost, paid,
         change_amount, payment_method, customer_id, customer_name, note,
         print_note, queue_number, created_at, updated_at, server_updated_at,
         deleted_at, device_id)
       VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`,
    )
    .bind(
      entityId,
      auth.storeId,
      toStringVal(payload.invoice),
      toNonEmptyString(payload.type, 'INCOME'),
      toNonEmptyString(payload.status, paid >= total ? 'LUNAS' : 'BELUM LUNAS'),
      toNumber(payload.subtotal, total),
      toNumber(payload.discount_amount, 0),
      toNumber(payload.shipping_fee, 0),
      toNumber(payload.service_fee, 0),
      toNumber(payload.tax_amount, 0),
      total,
      toNumber(payload.total_cost, 0),
      paid,
      changeAmount,
      toNonEmptyString(payload.payment_method, 'Cash'),
      toNullableString(payload.customer_id),
      toNonEmptyString(payload.customer_name, 'Tidak ada'),
      toStringVal(payload.note),
      toBoolInt(payload.print_note, 1),
      toNullableInt(payload.queue_number),
      createdAt,
      incomingUpdatedAt,
      serverTime,
      toNullableInt(payload.deleted_at),
      deviceId,
    )
    .run();
  return { status: 'applied', shouldRecord: true };
}

async function applyTransactionItemOperation(
  db: D1Database,
  auth: AuthContext,
  op: PushOperationInput,
  serverTime: number,
): Promise<OpOutcome> {
  if (op.operation !== 'INSERT' && op.operation !== 'UPSERT') {
    return { status: 'rejected', reason: 'INVALID_OP', shouldRecord: false };
  }
  const existing = await findExistingById(
    db,
    'transaction_items',
    op.entityId,
    false,
  );
  if (existing) {
    if (existing.store_id !== auth.storeId) {
      return {
        status: 'rejected',
        reason: 'FORBIDDEN_ENTITY',
        shouldRecord: false,
      };
    }
    return { status: 'skipped', reason: 'ALREADY_EXISTS', shouldRecord: true };
  }

  const transactionId = toStringVal(op.payload.transaction_id).trim();
  if (
    !transactionId ||
    !(await existsInStore(db, 'transactions', transactionId, auth.storeId))
  ) {
    return {
      status: 'rejected',
      reason: 'PARENT_NOT_FOUND',
      shouldRecord: false,
    };
  }

  await db
    .prepare(
      `INSERT INTO transaction_items
        (id, store_id, transaction_id, product_id, variant_id, product_name,
         category_name, sku, unit, unit_price, cost_price, qty,
         discount_amount, subtotal, options_json, server_updated_at)
       VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`,
    )
    .bind(
      op.entityId,
      auth.storeId,
      transactionId,
      toNullableString(op.payload.product_id),
      toNullableString(op.payload.variant_id),
      toStringVal(op.payload.product_name),
      toNonEmptyString(op.payload.category_name, 'Tanpa Kategori'),
      toNullableString(op.payload.sku),
      toNonEmptyString(op.payload.unit, 'pcs'),
      toNumber(op.payload.unit_price, 0),
      toNumber(op.payload.cost_price, 0),
      toNumber(op.payload.qty, 1),
      toNumber(op.payload.discount_amount, 0),
      toNumber(op.payload.subtotal, 0),
      parseJsonString(op.payload.options_json, '[]'),
      serverTime,
    )
    .run();
  return { status: 'applied', shouldRecord: true };
}

async function applyTransactionPaymentOperation(
  db: D1Database,
  auth: AuthContext,
  op: PushOperationInput,
  serverTime: number,
): Promise<OpOutcome> {
  if (op.operation !== 'INSERT' && op.operation !== 'UPSERT') {
    return { status: 'rejected', reason: 'INVALID_OP', shouldRecord: false };
  }
  const existing = await findExistingById(
    db,
    'transaction_payments',
    op.entityId,
    false,
  );
  if (existing) {
    if (existing.store_id !== auth.storeId) {
      return {
        status: 'rejected',
        reason: 'FORBIDDEN_ENTITY',
        shouldRecord: false,
      };
    }
    return { status: 'skipped', reason: 'ALREADY_EXISTS', shouldRecord: true };
  }

  const transactionId = toStringVal(op.payload.transaction_id).trim();
  const parentTrx = transactionId
    ? await db
        .prepare(
          `SELECT id, store_id, status, total, paid, updated_at
             FROM transactions
            WHERE id = ? AND store_id = ?`,
        )
        .bind(transactionId, auth.storeId)
        .first<ExistingTransactionRow>()
    : null;
  if (!parentTrx) {
    return {
      status: 'rejected',
      reason: 'PARENT_NOT_FOUND',
      shouldRecord: false,
    };
  }

  const paidAt = toInt(op.payload.paid_at, serverTime);
  const deviceId = toNonEmptyString(op.payload.device_id, auth.deviceId);
  await db
    .prepare(
      `INSERT INTO transaction_payments
        (id, store_id, transaction_id, amount, method, note, paid_at, server_updated_at, device_id)
       VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)`,
    )
    .bind(
      op.entityId,
      auth.storeId,
      transactionId,
      toNumber(op.payload.amount, 0),
      toNonEmptyString(op.payload.method, 'Cash'),
      toStringVal(op.payload.note),
      paidAt,
      serverTime,
      deviceId,
    )
    .run();

  const sumRow = await db
    .prepare(
      `SELECT COALESCE(SUM(amount), 0) AS total_paid
         FROM transaction_payments
        WHERE store_id = ? AND transaction_id = ?`,
    )
    .bind(auth.storeId, transactionId)
    .first<{ total_paid: number }>();
  const totalPaid = toNumber(sumRow?.total_paid, 0);

  if (totalPaid > parentTrx.paid) {
    const nextChange = Math.max(0, totalPaid - parentTrx.total);
    const nextStatus =
      parentTrx.status === 'DIBATALKAN'
        ? 'DIBATALKAN'
        : totalPaid >= parentTrx.total
          ? 'LUNAS'
          : 'BELUM LUNAS';
    await db
      .prepare(
        `UPDATE transactions
            SET paid = ?, change_amount = ?, status = ?, updated_at = ?, server_updated_at = ?
          WHERE id = ? AND store_id = ?`,
      )
      .bind(
        totalPaid,
        nextChange,
        nextStatus,
        Math.max(parentTrx.updated_at, paidAt),
        serverTime,
        transactionId,
        auth.storeId,
      )
      .run();
  }

  return { status: 'applied', shouldRecord: true };
}

async function applyStockMovementOperation(
  db: D1Database,
  auth: AuthContext,
  op: PushOperationInput,
  serverTime: number,
): Promise<OpOutcome> {
  if (op.operation !== 'INSERT' && op.operation !== 'UPSERT') {
    return { status: 'rejected', reason: 'INVALID_OP', shouldRecord: false };
  }
  const existing = await findExistingById(
    db,
    'stock_movements',
    op.entityId,
    false,
  );
  if (existing) {
    if (existing.store_id !== auth.storeId) {
      return {
        status: 'rejected',
        reason: 'FORBIDDEN_ENTITY',
        shouldRecord: false,
      };
    }
    return { status: 'skipped', reason: 'ALREADY_EXISTS', shouldRecord: true };
  }

  const productId = toStringVal(op.payload.product_id).trim();
  const variantId = toNullableString(op.payload.variant_id);
  if (
    !productId ||
    !(await existsInStore(db, 'products', productId, auth.storeId))
  ) {
    return {
      status: 'rejected',
      reason: 'PARENT_NOT_FOUND',
      shouldRecord: false,
    };
  }
  if (variantId) {
    const variantRow = await db
      .prepare(
        `SELECT id FROM product_variants
          WHERE id = ? AND store_id = ? AND parent_product_id = ?`,
      )
      .bind(variantId, auth.storeId, productId)
      .first<{ id: string }>();
    if (!variantRow) {
      return {
        status: 'rejected',
        reason: 'PARENT_NOT_FOUND',
        shouldRecord: false,
      };
    }
  }

  const delta = toNumber(op.payload.delta, 0);
  const createdAt = toInt(op.payload.created_at, serverTime);
  const deviceId = toNonEmptyString(op.payload.device_id, auth.deviceId);
  const insertMovement = db
    .prepare(
      `INSERT INTO stock_movements
        (id, store_id, product_id, variant_id, delta, reason, ref_id, note,
         created_at, server_updated_at, device_id)
       VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`,
    )
    .bind(
      op.entityId,
      auth.storeId,
      productId,
      variantId,
      delta,
      toNonEmptyString(op.payload.reason, 'MANUAL_ADJUST'),
      toNullableString(op.payload.ref_id),
      toStringVal(op.payload.note),
      createdAt,
      serverTime,
      deviceId,
    );
  const updateStock = variantId
    ? db
        .prepare(
          `UPDATE product_variants
              SET stock = stock + ?, server_updated_at = ?
            WHERE id = ? AND store_id = ?`,
        )
        .bind(delta, serverTime, variantId, auth.storeId)
    : db
        .prepare(
          `UPDATE products
              SET stock = stock + ?, server_updated_at = ?
            WHERE id = ? AND store_id = ?`,
        )
        .bind(delta, serverTime, productId, auth.storeId);

  await db.batch([insertMovement, updateStock]);
  return { status: 'applied', shouldRecord: true };
}

export function createSyncRoutes() {
  const routes = new Hono<AppEnv>();

  routes.post('/sync/push', requireAuth, async (c) => {
    const auth = c.get('auth');
    const maxBatchSize = getMaxBatchSize(c.env.MAX_SYNC_BATCH_SIZE);
    const body = await readJsonObject(c);
    if (!body || !Array.isArray(body.ops)) {
      return validationError(c, 'Field ops wajib berupa array.');
    }
    if (body.ops.length > maxBatchSize) {
      return c.json(
        {
          error: 'BATCH_TOO_LARGE',
          message: `Jumlah operasi melebihi batas maksimal ${maxBatchSize} per batch.`,
          maxBatchSize,
        },
        400,
      );
    }

    const serverTime = nextServerTimestamp();
    if (body.ops.length === 0) {
      return c.json({
        serverTime,
        applied: 0,
        skipped: 0,
        duplicates: 0,
        rejected: 0,
        results: [] as PushResult[],
      });
    }

    const results: PushResult[] = [];
    let applied = 0;
    let skipped = 0;
    let duplicates = 0;
    let rejected = 0;

    for (const rawOp of body.ops) {
      const { op, opId } = parsePushOperation(rawOp);
      if (!op) {
        rejected += 1;
        results.push({ opId, status: 'rejected', reason: 'INVALID_OP' });
        continue;
      }

      const processed = await c.env.DB.prepare(
        'SELECT store_id FROM sync_processed_ops WHERE op_id = ?',
      )
        .bind(op.opId)
        .first<{ store_id: string }>();
      if (processed) {
        if (processed.store_id === auth.storeId) {
          duplicates += 1;
          results.push({ opId: op.opId, status: 'duplicate' });
        } else {
          rejected += 1;
          results.push({
            opId: op.opId,
            status: 'rejected',
            reason: 'OP_ID_CONFLICT',
          });
        }
        continue;
      }

      let outcome: OpOutcome;
      switch (op.entityType) {
        case 'transactions':
          outcome = await applyTransactionOperation(
            c.env.DB,
            auth,
            op,
            serverTime,
          );
          break;
        case 'transaction_items':
          outcome = await applyTransactionItemOperation(
            c.env.DB,
            auth,
            op,
            serverTime,
          );
          break;
        case 'transaction_payments':
          outcome = await applyTransactionPaymentOperation(
            c.env.DB,
            auth,
            op,
            serverTime,
          );
          break;
        case 'stock_movements':
          outcome = await applyStockMovementOperation(
            c.env.DB,
            auth,
            op,
            serverTime,
          );
          break;
        default:
          outcome = await applyLwwOperation(c.env.DB, auth, op, serverTime);
          break;
      }

      if (outcome.shouldRecord) {
        await recordProcessedOp(c.env.DB, auth, op, serverTime);
      }

      if (outcome.status === 'applied') applied += 1;
      else if (outcome.status === 'skipped') skipped += 1;
      else rejected += 1;

      results.push({
        opId: op.opId,
        status: outcome.status,
        ...(outcome.reason ? { reason: outcome.reason } : {}),
      });
    }

    await c.env.DB.prepare(
      'UPDATE devices SET last_sync_at = ? WHERE id = ? AND store_id = ?',
    )
      .bind(serverTime, auth.deviceId, auth.storeId)
      .run();

    return c.json({
      serverTime,
      applied,
      skipped,
      duplicates,
      rejected,
      results,
    });
  });

  routes.get('/sync/pull', requireAuth, async (c) => {
    const auth = c.get('auth');
    const maxBatchSize = getMaxBatchSize(c.env.MAX_SYNC_BATCH_SIZE);

    const rawSince = c.req.query('since');
    let since = 0;
    if (rawSince !== undefined && rawSince !== '') {
      const parsed = Number(rawSince);
      if (!Number.isFinite(parsed) || parsed < 0 || !Number.isInteger(parsed)) {
        return validationError(c, 'Parameter since harus integer >= 0.');
      }
      since = parsed;
    }

    const rawLimit = c.req.query('limit');
    let limit = maxBatchSize;
    if (rawLimit !== undefined && rawLimit !== '') {
      const parsed = Number(rawLimit);
      if (!Number.isFinite(parsed) || !Number.isInteger(parsed) || parsed <= 0) {
        return validationError(c, 'Parameter limit harus integer > 0.');
      }
      limit = Math.min(parsed, maxBatchSize);
    }

    const rawCursor = c.req.query('cursor');
    let cursor: PullCursor | null = null;
    if (rawCursor !== undefined && rawCursor !== '') {
      cursor = decodeCursor(rawCursor);
      if (!cursor) {
        return c.json(
          {
            error: 'INVALID_CURSOR',
            message: 'Cursor sinkronisasi tidak valid.',
          },
          400,
        );
      }
    }

    const startTableIndex = cursor ? cursor.t : 0;
    const collected: Array<{
      tableIndex: number;
      entityType: SyncEntityType;
      entityId: string;
      serverUpdatedAt: number;
      deleted: boolean;
      data: Record<string, unknown>;
    }> = [];

    for (let i = startTableIndex; i < SYNCED_TABLES.length; i += 1) {
      const remaining = limit + 1 - collected.length;
      if (remaining <= 0) break;

      const table = SYNCED_TABLES[i];
      const pkExpr = pkExpressionForTable(table);
      const query =
        cursor && i === cursor.t
          ? c.env.DB.prepare(
              `SELECT *, (${pkExpr}) AS _sync_pk
                 FROM ${table}
                WHERE store_id = ?
                  AND ((server_updated_at = ? AND (${pkExpr}) > ?) OR server_updated_at > ?)
                ORDER BY server_updated_at ASC, (${pkExpr}) ASC
                LIMIT ?`,
            ).bind(auth.storeId, cursor.s, cursor.k, cursor.s, remaining)
          : c.env.DB.prepare(
              `SELECT *, (${pkExpr}) AS _sync_pk
                 FROM ${table}
                WHERE store_id = ? AND server_updated_at > ?
                ORDER BY server_updated_at ASC, (${pkExpr}) ASC
                LIMIT ?`,
            ).bind(auth.storeId, since, remaining);

      const rows = await query.all<Record<string, unknown>>();
      for (const row of rows.results ?? []) {
        const entityId = toStringVal(row._sync_pk);
        const serverUpdatedAt = toInt(row.server_updated_at, 0);
        const data: Record<string, unknown> = { ...row };
        delete data.store_id;
        delete data.server_updated_at;
        delete data._sync_pk;

        collected.push({
          tableIndex: i,
          entityType: table,
          entityId,
          serverUpdatedAt,
          deleted: data.deleted_at !== null && data.deleted_at !== undefined,
          data,
        });
      }
    }

    const hasMore = collected.length > limit;
    const page = hasMore ? collected.slice(0, limit) : collected;
    let maxSeen = cursor ? cursor.max : since;
    for (const item of page) {
      if (item.serverUpdatedAt > maxSeen) {
        maxSeen = item.serverUpdatedAt;
      }
    }

    const serverTime = nextServerTimestamp();
    let nextCursor: string | null = null;
    let nextSince: number | null = null;

    if (hasMore && page.length > 0) {
      const last = page[page.length - 1];
      nextCursor = encodeCursor({
        t: last.tableIndex,
        s: last.serverUpdatedAt,
        k: last.entityId,
        max: maxSeen,
      });
    } else {
      nextSince = Math.max(since, maxSeen);
      await c.env.DB.prepare(
        'UPDATE devices SET last_sync_at = ? WHERE id = ? AND store_id = ?',
      )
        .bind(serverTime, auth.deviceId, auth.storeId)
        .run();
    }

    return c.json({
      changes: page.map(
        ({ entityType, entityId, serverUpdatedAt, deleted, data }) => ({
          entityType,
          entityId,
          serverUpdatedAt,
          deleted,
          data,
        }),
      ),
      hasMore,
      nextCursor,
      nextSince,
      serverTime,
    });
  });

  return routes;
}
