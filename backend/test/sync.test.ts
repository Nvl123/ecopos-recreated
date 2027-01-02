import { describe, expect, it } from 'vitest';

import { createApp } from '../src/app';
import type { Env } from '../src/types';
import { InMemoryR2Bucket } from './memory-r2';
import { InMemoryD1 } from './sqlite-d1';

const JWT_SECRET = 'test-secret-that-is-long-enough-for-hs256';

function createTestContext(maxBatchSize = '500') {
  const d1 = new InMemoryD1();
  const r2 = new InMemoryR2Bucket();
  const env: Env = {
    DB: d1.asD1Database(),
    MEDIA_BUCKET: r2.asR2Bucket(),
    APP_ENV: 'test',
    API_VERSION: '0.1.0',
    SYNC_STRATEGY: 'near-realtime-v1',
    MAX_SYNC_BATCH_SIZE: maxBatchSize,
    JWT_SECRET,
  };
  const app = createApp();

  async function request(
    path: string,
    options?: {
      method?: string;
      body?: unknown;
      token?: string;
    },
  ) {
    const headers: Record<string, string> = {};
    if (options?.body !== undefined) {
      headers['Content-Type'] = 'application/json';
    }
    if (options?.token) {
      headers.Authorization = `Bearer ${options.token}`;
    }
    return app.request(
      path,
      {
        method: options?.method ?? 'GET',
        headers,
        body:
          options?.body === undefined
            ? undefined
            : JSON.stringify(options.body),
      },
      env,
    );
  }

  async function register(suffix: string, deviceName = `Kasir ${suffix}`) {
    const res = await request('/auth/register', {
      method: 'POST',
      body: {
        storeName: `Toko ${suffix}`,
        email: `toko${suffix}@example.com`,
        password: 'password123',
        deviceName,
        platform: 'android',
      },
    });
    expect(res.status).toBe(201);
    return (await res.json()) as {
      token: string;
      store: { id: string; email: string };
      device: { id: string };
    };
  }

  async function login(email: string, deviceName: string) {
    const res = await request('/auth/login', {
      method: 'POST',
      body: { email, password: 'password123', deviceName, platform: 'android' },
    });
    expect(res.status).toBe(200);
    return (await res.json()) as {
      token: string;
      store: { id: string; email: string };
      device: { id: string };
    };
  }

  return { app, env, d1, r2, request, register, login };
}

interface PushResponseBody {
  serverTime: number;
  applied: number;
  skipped: number;
  duplicates: number;
  rejected: number;
  results: Array<{ opId: string; status: string; reason?: string }>;
}

interface PullResponseBody {
  changes: Array<{
    entityType: string;
    entityId: string;
    serverUpdatedAt: number;
    deleted: boolean;
    data: Record<string, unknown>;
  }>;
  hasMore: boolean;
  nextCursor: string | null;
  nextSince: number | null;
  serverTime: number;
}

describe('Sync routes (/sync/push & /sync/pull)', () => {
  it('rejects unauthenticated and revoked-device requests', async () => {
    const ctx = createTestContext();
    const store = await ctx.register('auth');

    expect(
      (await ctx.request('/sync/push', { method: 'POST', body: { ops: [] } }))
        .status,
    ).toBe(401);
    expect((await ctx.request('/sync/pull')).status).toBe(401);

    await ctx.request('/auth/logout', { method: 'POST', token: store.token });
    expect(
      (
        await ctx.request('/sync/push', {
          method: 'POST',
          token: store.token,
          body: { ops: [] },
        })
      ).status,
    ).toBe(401);
    expect(
      (await ctx.request('/sync/pull', { token: store.token })).status,
    ).toBe(401);
  });

  it('validates push body shape and enforces MAX_SYNC_BATCH_SIZE', async () => {
    const ctx = createTestContext('2');
    const store = await ctx.register('batch');

    const badBody = await ctx.request('/sync/push', {
      method: 'POST',
      token: store.token,
      body: { ops: 'not-an-array' },
    });
    expect(badBody.status).toBe(400);
    expect(await badBody.json()).toMatchObject({ error: 'VALIDATION_ERROR' });

    const tooLarge = await ctx.request('/sync/push', {
      method: 'POST',
      token: store.token,
      body: { ops: [{}, {}, {}] },
    });
    expect(tooLarge.status).toBe(400);
    expect(await tooLarge.json()).toMatchObject({
      error: 'BATCH_TOO_LARGE',
      maxBatchSize: 2,
    });

    const empty = await ctx.request('/sync/push', {
      method: 'POST',
      token: store.token,
      body: { ops: [] },
    });
    expect(empty.status).toBe(200);
    expect(await empty.json()).toMatchObject({
      applied: 0,
      skipped: 0,
      duplicates: 0,
      rejected: 0,
      results: [],
    });
  });

  it('syncs master data across all 11 LWW tables including boolean coercion, reorder, discount links, and soft delete', async () => {
    const ctx = createTestContext();
    const store = await ctx.register('master');
    const t1 = 1000;
    const t2 = 2000;

    const pushRes = await ctx.request('/sync/push', {
      method: 'POST',
      token: store.token,
      body: {
        ops: [
          {
            opId: 'op-set-1',
            entityType: 'app_settings',
            entityId: 'currency',
            operation: 'UPSERT',
            payload: { key: 'currency', value: 'IDR', updated_at: t1 },
          },
          {
            opId: 'op-cat-1',
            entityType: 'categories',
            entityId: 'cat-1',
            operation: 'UPSERT',
            payload: {
              id: 'cat-1',
              name: 'Minuman',
              color_value: 0xff00aa00,
              sort_order: 2,
              updated_at: t1,
            },
          },
          {
            opId: 'op-cat-reorder',
            entityType: 'categories',
            entityId: 'cat-1',
            operation: 'REORDER',
            payload: { id: 'cat-1', sort_order: 0, updated_at: t2 },
          },
          {
            opId: 'op-unit-1',
            entityType: 'units',
            entityId: 'unit-kg',
            operation: 'UPSERT',
            payload: {
              id: 'unit-kg',
              name: 'kg',
              is_fraction: true,
              updated_at: t1,
            },
          },
          {
            opId: 'op-pm-1',
            entityType: 'payment_methods',
            entityId: 'pm-cash',
            operation: 'UPSERT',
            payload: {
              id: 'pm-cash',
              name: 'Cash',
              is_default: true,
              updated_at: t1,
            },
          },
          {
            opId: 'op-prod-1',
            entityType: 'products',
            entityId: 'prod-1',
            operation: 'UPSERT',
            payload: {
              id: 'prod-1',
              name: 'Kopi Susu',
              sku: 'KOPI-1',
              barcode: '8990001',
              category_id: 'cat-1',
              sales_price: 15000,
              product_cost: 8000,
              stock: 20,
              warning_limit: 5,
              unit: 'pcs',
              is_featured: true,
              unlimited: false,
              has_variants: true,
              wholesale_enabled: true,
              updated_at: t1,
            },
          },
          {
            opId: 'op-var-1',
            entityType: 'product_variants',
            entityId: 'var-1',
            operation: 'UPSERT',
            payload: {
              id: 'var-1',
              parent_product_id: 'prod-1',
              parent_sku: 'KOPI-1',
              name: 'Besar',
              sales_price: 20000,
              product_cost: 10000,
              stock: 10,
              unlimited: false,
              updated_at: t1,
            },
          },
          {
            opId: 'op-ws-1',
            entityType: 'product_wholesales',
            entityId: 'ws-1',
            operation: 'UPSERT',
            payload: {
              id: 'ws-1',
              product_id: 'prod-1',
              variant_id: 'var-1',
              parent_sku: 'KOPI-1',
              minimum_qty: 10,
              sales_price: 17000,
              updated_at: t1,
            },
          },
          {
            opId: 'op-opt-1',
            entityType: 'product_options',
            entityId: 'opt-1',
            operation: 'UPSERT',
            payload: {
              id: 'opt-1',
              product_id: 'prod-1',
              title: 'Topping',
              name: 'Boba',
              sales_price: 3000,
              product_cost: 1000,
              updated_at: t1,
            },
          },
          {
            opId: 'op-cust-1',
            entityType: 'customers',
            entityId: 'cust-1',
            operation: 'UPSERT',
            payload: {
              id: 'cust-1',
              name: 'Budi',
              phone: '08123456789',
              updated_at: t1,
            },
          },
          {
            opId: 'op-disc-1',
            entityType: 'discounts',
            entityId: 'disc-1',
            operation: 'UPSERT',
            payload: {
              id: 'disc-1',
              name: 'Promo Kopi',
              promo_code: 'KOPI10',
              is_percent: true,
              value: 10,
              restrict_to_products: true,
              product_ids: ['prod-1'],
              updated_at: t1,
            },
          },
        ],
      },
    });
    expect(pushRes.status).toBe(200);
    const pushBody = (await pushRes.json()) as PushResponseBody;
    expect(pushBody.applied).toBe(11);
    expect(pushBody.rejected).toBe(0);

    // Soft delete customer
    const delRes = await ctx.request('/sync/push', {
      method: 'POST',
      token: store.token,
      body: {
        ops: [
          {
            opId: 'op-cust-del',
            entityType: 'customers',
            entityId: 'cust-1',
            operation: 'DELETE',
            payload: { id: 'cust-1', deleted_at: t2, updated_at: t2 },
          },
        ],
      },
    });
    expect(((await delRes.json()) as PushResponseBody).applied).toBe(1);

    const pullRes = await ctx.request('/sync/pull?since=0', {
      token: store.token,
    });
    expect(pullRes.status).toBe(200);
    const pullBody = (await pullRes.json()) as PullResponseBody;
    expect(pullBody.hasMore).toBe(false);
    expect(pullBody.changes).toHaveLength(11);

    const byType = (type: string) =>
      pullBody.changes.find((c) => c.entityType === type);
    expect(byType('categories')?.data.sort_order).toBe(0);
    expect(byType('units')?.data.is_fraction).toBe(1);
    expect(byType('payment_methods')?.data.is_default).toBe(1);
    expect(byType('products')?.data.is_featured).toBe(1);
    expect(byType('products')?.data.unlimited).toBe(0);
    expect(byType('discount_products')?.entityId).toBe('disc-1:prod-1');
    expect(byType('customers')?.deleted).toBe(true);
    expect(byType('customers')?.data.deleted_at).toBe(t2);
  });

  it('enforces idempotency via opId and LWW conflict resolution', async () => {
    const ctx = createTestContext();
    const store = await ctx.register('lww');

    const op1 = {
      opId: 'op-prod-initial',
      entityType: 'products',
      entityId: 'prod-1',
      operation: 'UPSERT',
      payload: {
        id: 'prod-1',
        name: 'Teh Botol',
        sales_price: 5000,
        updated_at: 2000,
      },
    };
    const first = (await (
      await ctx.request('/sync/push', {
        method: 'POST',
        token: store.token,
        body: { ops: [op1] },
      })
    ).json()) as PushResponseBody;
    expect(first.applied).toBe(1);

    // Retry same opId -> duplicate
    const retry = (await (
      await ctx.request('/sync/push', {
        method: 'POST',
        token: store.token,
        body: { ops: [op1] },
      })
    ).json()) as PushResponseBody;
    expect(retry.duplicates).toBe(1);
    expect(retry.results[0]).toEqual({
      opId: 'op-prod-initial',
      status: 'duplicate',
    });

    // Older updated_at -> STALE_LWW
    const stale = (await (
      await ctx.request('/sync/push', {
        method: 'POST',
        token: store.token,
        body: {
          ops: [
            {
              opId: 'op-prod-stale',
              entityType: 'products',
              entityId: 'prod-1',
              operation: 'UPSERT',
              payload: {
                id: 'prod-1',
                name: 'Teh Lama',
                sales_price: 4000,
                updated_at: 1000,
              },
            },
          ],
        },
      })
    ).json()) as PushResponseBody;
    expect(stale.skipped).toBe(1);
    expect(stale.results[0]).toMatchObject({
      opId: 'op-prod-stale',
      status: 'skipped',
      reason: 'STALE_LWW',
    });

    // Newer updated_at -> applied
    const newer = (await (
      await ctx.request('/sync/push', {
        method: 'POST',
        token: store.token,
        body: {
          ops: [
            {
              opId: 'op-prod-new',
              entityType: 'products',
              entityId: 'prod-1',
              operation: 'UPSERT',
              payload: {
                id: 'prod-1',
                name: 'Teh Botol Jumbo',
                sales_price: 7000,
                updated_at: 3000,
              },
            },
          ],
        },
      })
    ).json()) as PushResponseBody;
    expect(newer.applied).toBe(1);

    const row = await ctx.env.DB.prepare(
      'SELECT name, sales_price FROM products WHERE id = ?',
    )
      .bind('prod-1')
      .first<{ name: string; sales_price: number }>();
    expect(row).toEqual({ name: 'Teh Botol Jumbo', sales_price: 7000 });
  });

  it('handles append-only transactions, items, installment payments, cancel, and note updates', async () => {
    const ctx = createTestContext();
    const store = await ctx.register('trx');

    const push1 = (await (
      await ctx.request('/sync/push', {
        method: 'POST',
        token: store.token,
        body: {
          ops: [
            {
              opId: 'op-trx-1',
              entityType: 'transactions',
              entityId: 'trx-1',
              operation: 'INSERT',
              payload: {
                id: 'trx-1',
                invoice: 'INV-001',
                type: 'INCOME',
                status: 'BELUM LUNAS',
                subtotal: 100000,
                total: 100000,
                paid: 0,
                created_at: 1000,
                updated_at: 1000,
              },
            },
            {
              opId: 'op-item-1',
              entityType: 'transaction_items',
              entityId: 'item-1',
              operation: 'INSERT',
              payload: {
                id: 'item-1',
                transaction_id: 'trx-1',
                product_name: 'Kopi',
                unit_price: 50000,
                qty: 2,
                subtotal: 100000,
                options_json: [{ name: 'Gula Aren' }],
              },
            },
            {
              opId: 'op-pay-1',
              entityType: 'transaction_payments',
              entityId: 'pay-1',
              operation: 'INSERT',
              payload: {
                id: 'pay-1',
                transaction_id: 'trx-1',
                amount: 40000,
                method: 'Cash',
                note: 'DP',
                paid_at: 1100,
              },
            },
            {
              opId: 'op-trx-dup',
              entityType: 'transactions',
              entityId: 'trx-1',
              operation: 'INSERT',
              payload: {
                id: 'trx-1',
                invoice: 'INV-DUP',
                total: 999,
                created_at: 1200,
                updated_at: 1200,
              },
            },
          ],
        },
      })
    ).json()) as PushResponseBody;
    expect(push1.applied).toBe(3);
    expect(push1.skipped).toBe(1);
    expect(push1.results[3]).toMatchObject({ reason: 'ALREADY_EXISTS' });

    let trx = await ctx.env.DB.prepare(
      'SELECT paid, status, note FROM transactions WHERE id = ?',
    )
      .bind('trx-1')
      .first<{ paid: number; status: string; note: string }>();
    expect(trx).toEqual({ paid: 40000, status: 'BELUM LUNAS', note: '' });

    // Second installment completes payment, then update note, then cancel
    const push2 = (await (
      await ctx.request('/sync/push', {
        method: 'POST',
        token: store.token,
        body: {
          ops: [
            {
              opId: 'op-pay-2',
              entityType: 'transaction_payments',
              entityId: 'pay-2',
              operation: 'INSERT',
              payload: {
                id: 'pay-2',
                transaction_id: 'trx-1',
                amount: 60000,
                method: 'Transfer',
                note: 'Pelunasan',
                paid_at: 2000,
              },
            },
            {
              opId: 'op-note-1',
              entityType: 'transactions',
              entityId: 'trx-1',
              operation: 'UPDATE_NOTE',
              payload: { id: 'trx-1', note: 'Lunas transfer', updated_at: 2100 },
            },
          ],
        },
      })
    ).json()) as PushResponseBody;
    expect(push2.applied).toBe(2);

    trx = await ctx.env.DB.prepare(
      'SELECT paid, status, note FROM transactions WHERE id = ?',
    )
      .bind('trx-1')
      .first<{ paid: number; status: string; note: string }>();
    expect(trx).toEqual({
      paid: 100000,
      status: 'LUNAS',
      note: 'Lunas transfer',
    });

    const cancelRes = (await (
      await ctx.request('/sync/push', {
        method: 'POST',
        token: store.token,
        body: {
          ops: [
            {
              opId: 'op-cancel-1',
              entityType: 'transactions',
              entityId: 'trx-1',
              operation: 'CANCEL',
              payload: { id: 'trx-1', updated_at: 3000 },
            },
          ],
        },
      })
    ).json()) as PushResponseBody;
    expect(cancelRes.applied).toBe(1);

    trx = await ctx.env.DB.prepare(
      'SELECT paid, status, note FROM transactions WHERE id = ?',
    )
      .bind('trx-1')
      .first<{ paid: number; status: string; note: string }>();
    expect(trx).toEqual({
      paid: 100000,
      status: 'DIBATALKAN',
      note: 'Lunas transfer',
    });
  });

  it('applies concurrent 2-device stock_movements deltas without losing stock on metadata upsert', async () => {
    const ctx = createTestContext();
    const deviceA = await ctx.register('stock', 'HP A');
    const deviceB = await ctx.login(deviceA.store.email, 'HP B');

    // Device A creates product with initial stock 10
    await ctx.request('/sync/push', {
      method: 'POST',
      token: deviceA.token,
      body: {
        ops: [
          {
            opId: 'op-p-init',
            entityType: 'products',
            entityId: 'prod-stok',
            operation: 'UPSERT',
            payload: {
              id: 'prod-stok',
              name: 'Gula 1kg',
              sales_price: 18000,
              stock: 10,
              unlimited: false,
              updated_at: 1000,
            },
          },
        ],
      },
    });

    // Offline sales from A (-2) and B (-1)
    const saleA = (await (
      await ctx.request('/sync/push', {
        method: 'POST',
        token: deviceA.token,
        body: {
          ops: [
            {
              opId: 'op-sm-a',
              entityType: 'stock_movements',
              entityId: 'sm-a',
              operation: 'INSERT',
              payload: {
                id: 'sm-a',
                product_id: 'prod-stok',
                delta: -2,
                reason: 'SALE',
                created_at: 1500,
              },
            },
          ],
        },
      })
    ).json()) as PushResponseBody;
    const saleB = (await (
      await ctx.request('/sync/push', {
        method: 'POST',
        token: deviceB.token,
        body: {
          ops: [
            {
              opId: 'op-sm-b',
              entityType: 'stock_movements',
              entityId: 'sm-b',
              operation: 'INSERT',
              payload: {
                id: 'sm-b',
                product_id: 'prod-stok',
                delta: -1,
                reason: 'SALE',
                created_at: 1600,
              },
            },
          ],
        },
      })
    ).json()) as PushResponseBody;
    expect(saleA.applied).toBe(1);
    expect(saleB.applied).toBe(1);

    // Re-sending same movement entityId with new opId must NOT deduct again
    const dupMovement = (await (
      await ctx.request('/sync/push', {
        method: 'POST',
        token: deviceA.token,
        body: {
          ops: [
            {
              opId: 'op-sm-a-new-op',
              entityType: 'stock_movements',
              entityId: 'sm-a',
              operation: 'INSERT',
              payload: {
                id: 'sm-a',
                product_id: 'prod-stok',
                delta: -2,
                reason: 'SALE',
                created_at: 1500,
              },
            },
          ],
        },
      })
    ).json()) as PushResponseBody;
    expect(dupMovement.skipped).toBe(1);

    // Metadata update with stale stock: 8 MUST NOT clobber current stock 7
    const metaUpdate = (await (
      await ctx.request('/sync/push', {
        method: 'POST',
        token: deviceA.token,
        body: {
          ops: [
            {
              opId: 'op-p-meta',
              entityType: 'products',
              entityId: 'prod-stok',
              operation: 'UPSERT',
              payload: {
                id: 'prod-stok',
                name: 'Gula Pasir 1kg',
                sales_price: 19000,
                stock: 8,
                unlimited: false,
                updated_at: 2000,
              },
            },
          ],
        },
      })
    ).json()) as PushResponseBody;
    expect(metaUpdate.applied).toBe(1);

    const row = await ctx.env.DB.prepare(
      'SELECT name, sales_price, stock FROM products WHERE id = ?',
    )
      .bind('prod-stok')
      .first<{ name: string; sales_price: number; stock: number }>();
    expect(row).toEqual({
      name: 'Gula Pasir 1kg',
      sales_price: 19000,
      stock: 7,
    });
  });

  it('paginates /sync/pull cleanly across tables with identical server_updated_at', async () => {
    const ctx = createTestContext();
    const store = await ctx.register('page');

    // Push 7 records in a single batch so all share identical server_updated_at
    await ctx.request('/sync/push', {
      method: 'POST',
      token: store.token,
      body: {
        ops: [
          {
            opId: 'op-c1',
            entityType: 'categories',
            entityId: 'cat-1',
            operation: 'UPSERT',
            payload: { id: 'cat-1', name: 'A', color_value: 1, updated_at: 10 },
          },
          {
            opId: 'op-c2',
            entityType: 'categories',
            entityId: 'cat-2',
            operation: 'UPSERT',
            payload: { id: 'cat-2', name: 'B', color_value: 2, updated_at: 10 },
          },
          {
            opId: 'op-p1',
            entityType: 'products',
            entityId: 'prod-1',
            operation: 'UPSERT',
            payload: { id: 'prod-1', name: 'P1', updated_at: 10 },
          },
          {
            opId: 'op-p2',
            entityType: 'products',
            entityId: 'prod-2',
            operation: 'UPSERT',
            payload: { id: 'prod-2', name: 'P2', updated_at: 10 },
          },
          {
            opId: 'op-p3',
            entityType: 'products',
            entityId: 'prod-3',
            operation: 'UPSERT',
            payload: { id: 'prod-3', name: 'P3', updated_at: 10 },
          },
          {
            opId: 'op-cu1',
            entityType: 'customers',
            entityId: 'cust-1',
            operation: 'UPSERT',
            payload: { id: 'cust-1', name: 'C1', updated_at: 10 },
          },
          {
            opId: 'op-cu2',
            entityType: 'customers',
            entityId: 'cust-2',
            operation: 'UPSERT',
            payload: { id: 'cust-2', name: 'C2', updated_at: 10 },
          },
        ],
      },
    });

    const seenKeys: string[] = [];
    let cursor: string | null = null;
    let nextSince: number | null = null;
    let pages = 0;

    do {
      const qs = cursor
        ? `/sync/pull?since=0&limit=3&cursor=${encodeURIComponent(cursor)}`
        : '/sync/pull?since=0&limit=3';
      const res = await ctx.request(qs, { token: store.token });
      expect(res.status).toBe(200);
      const body = (await res.json()) as PullResponseBody;
      pages += 1;
      for (const change of body.changes) {
        seenKeys.push(`${change.entityType}:${change.entityId}`);
      }
      cursor = body.hasMore ? body.nextCursor : null;
      nextSince = body.nextSince;
    } while (cursor);

    expect(pages).toBe(3);
    expect(seenKeys).toEqual([
      'categories:cat-1',
      'categories:cat-2',
      'products:prod-1',
      'products:prod-2',
      'products:prod-3',
      'customers:cust-1',
      'customers:cust-2',
    ]);
    expect(nextSince).toEqual(expect.any(Number));

    // Incremental pull returns nothing when no newer changes exist
    const inc = (await (
      await ctx.request(`/sync/pull?since=${nextSince}`, {
        token: store.token,
      })
    ).json()) as PullResponseBody;
    expect(inc.changes).toEqual([]);
    expect(inc.hasMore).toBe(false);

    // Malformed cursor -> 400
    const badCursor = await ctx.request('/sync/pull?cursor=not-valid-base64', {
      token: store.token,
    });
    expect(badCursor.status).toBe(400);
    expect(await badCursor.json()).toMatchObject({ error: 'INVALID_CURSOR' });
  });

  it('isolates synced data and rejects cross-store entity overwrites', async () => {
    const ctx = createTestContext();
    const storeA = await ctx.register('isoa');
    const storeB = await ctx.register('isob');

    await ctx.request('/sync/push', {
      method: 'POST',
      token: storeA.token,
      body: {
        ops: [
          {
            opId: 'op-a-prod',
            entityType: 'products',
            entityId: 'shared-id',
            operation: 'UPSERT',
            payload: { id: 'shared-id', name: 'Milik A', updated_at: 1000 },
          },
        ],
      },
    });

    const hijack = (await (
      await ctx.request('/sync/push', {
        method: 'POST',
        token: storeB.token,
        body: {
          ops: [
            {
              opId: 'op-b-hijack',
              entityType: 'products',
              entityId: 'shared-id',
              operation: 'UPSERT',
              payload: { id: 'shared-id', name: 'Milik B', updated_at: 9999 },
            },
          ],
        },
      })
    ).json()) as PushResponseBody;
    expect(hijack.rejected).toBe(1);
    expect(hijack.results[0]).toMatchObject({ reason: 'FORBIDDEN_ENTITY' });

    const pullB = (await (
      await ctx.request('/sync/pull?since=0', { token: storeB.token })
    ).json()) as PullResponseBody;
    expect(pullB.changes).toEqual([]);
  });
});
