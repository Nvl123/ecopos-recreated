import { describe, expect, it } from 'vitest';

import { createApp } from '../src/app';
import type { Env } from '../src/types';
import { InMemoryR2Bucket } from './memory-r2';
import { InMemoryD1 } from './sqlite-d1';

const JWT_SECRET = 'test-secret-that-is-long-enough-for-hs256';

function createContext() {
  const d1 = new InMemoryD1();
  const r2 = new InMemoryR2Bucket();
  const env: Env = {
    DB: d1.asD1Database(),
    MEDIA_BUCKET: r2.asR2Bucket(),
    APP_ENV: 'test',
    API_VERSION: '0.1.0',
    SYNC_STRATEGY: 'near-realtime-v1',
    MAX_SYNC_BATCH_SIZE: '500',
    JWT_SECRET,
  };
  const app = createApp();

  async function request(
    path: string,
    options?: { method?: string; body?: unknown; token?: string },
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
        body: options?.body === undefined ? undefined : JSON.stringify(options.body),
      },
      env,
    );
  }

  async function registerAndPair() {
    const reg = await request('/auth/register', {
      method: 'POST',
      body: {
        storeName: 'Toko Bersama',
        email: 'bersama@example.com',
        password: 'password123',
        deviceName: 'HP Kasir A',
        platform: 'android',
      },
    });
    expect(reg.status).toBe(201);
    const deviceA = (await reg.json()) as {
      token: string;
      store: { id: string };
      device: { id: string };
    };

    const codeRes = await request('/devices/pairing-codes', {
      method: 'POST',
      token: deviceA.token,
      body: { expiresInMinutes: 10 },
    });
    expect(codeRes.status).toBe(201);
    const { code } = (await codeRes.json()) as { code: string };

    const pairRes = await request('/devices/pair', {
      method: 'POST',
      body: { code, name: 'HP Kasir B', platform: 'android' },
    });
    expect(pairRes.status).toBe(201);
    const deviceB = (await pairRes.json()) as {
      token: string;
      store: { id: string };
      device: { id: string };
    };

    expect(deviceB.store.id).toBe(deviceA.store.id);
    return { deviceA, deviceB };
  }

  return { env, request, registerAndPair };
}

describe('Backend 2-device concurrency integration', () => {
  it('pairs HP B into HP A store and propagates full transaction with stock delta', async () => {
    const ctx = createContext();
    const { deviceA, deviceB } = await ctx.registerAndPair();

    const pushRes = await ctx.request('/sync/push', {
      method: 'POST',
      token: deviceA.token,
      body: {
        ops: [
          {
            opId: 'op-cat',
            entityType: 'categories',
            entityId: 'cat-1',
            operation: 'UPSERT',
            payload: { id: 'cat-1', name: 'Sembako', color_value: 1, updated_at: 1000 },
          },
          {
            opId: 'op-prod',
            entityType: 'products',
            entityId: 'prod-1',
            operation: 'UPSERT',
            payload: {
              id: 'prod-1',
              name: 'Gula 1kg',
              category_id: 'cat-1',
              sales_price: 15000,
              stock: 10,
              unlimited: false,
              updated_at: 1000,
            },
          },
          {
            opId: 'op-trx',
            entityType: 'transactions',
            entityId: 'trx-a',
            operation: 'INSERT',
            payload: {
              id: 'trx-a',
              invoice: 'INV-A1',
              type: 'INCOME',
              status: 'LUNAS',
              total: 30000,
              paid: 30000,
              created_at: 1100,
              updated_at: 1100,
            },
          },
          {
            opId: 'op-item',
            entityType: 'transaction_items',
            entityId: 'item-a',
            operation: 'INSERT',
            payload: {
              id: 'item-a',
              transaction_id: 'trx-a',
              product_id: 'prod-1',
              product_name: 'Gula 1kg',
              unit_price: 15000,
              qty: 2,
              subtotal: 30000,
            },
          },
          {
            opId: 'op-pay',
            entityType: 'transaction_payments',
            entityId: 'pay-a',
            operation: 'INSERT',
            payload: {
              id: 'pay-a',
              transaction_id: 'trx-a',
              amount: 30000,
              method: 'Cash',
              paid_at: 1100,
            },
          },
          {
            opId: 'op-sm-a',
            entityType: 'stock_movements',
            entityId: 'sm-a',
            operation: 'INSERT',
            payload: {
              id: 'sm-a',
              product_id: 'prod-1',
              delta: -2,
              reason: 'SALE',
              ref_id: 'trx-a',
              created_at: 1100,
            },
          },
        ],
      },
    });
    expect(pushRes.status).toBe(200);
    expect(await pushRes.json()).toMatchObject({ applied: 6, rejected: 0 });

    const pullRes = await ctx.request('/sync/pull?since=0', {
      token: deviceB.token,
    });
    expect(pullRes.status).toBe(200);
    const pullBody = (await pullRes.json()) as {
      changes: Array<{ entityType: string; entityId: string; data: Record<string, unknown> }>;
    };
    expect(pullBody.changes).toHaveLength(6);
    const productChange = pullBody.changes.find((c) => c.entityType === 'products');
    expect(productChange?.data.stock).toBe(8);
  });

  it('reconciles simultaneous offline sales, stale metadata edit, and duplicate retry on D1', async () => {
    const ctx = createContext();
    const { deviceA, deviceB } = await ctx.registerAndPair();

    await ctx.request('/sync/push', {
      method: 'POST',
      token: deviceA.token,
      body: {
        ops: [
          {
            opId: 'op-init-p',
            entityType: 'products',
            entityId: 'prod-1',
            operation: 'UPSERT',
            payload: {
              id: 'prod-1',
              name: 'Kopi',
              sales_price: 20000,
              stock: 10,
              unlimited: false,
              updated_at: 1000,
            },
          },
        ],
      },
    });

    const batchB = {
      ops: [
        {
          opId: 'op-trx-b',
          entityType: 'transactions',
          entityId: 'trx-b',
          operation: 'INSERT',
          payload: {
            id: 'trx-b',
            invoice: 'INV-B1',
            total: 20000,
            paid: 20000,
            created_at: 1500,
            updated_at: 1500,
          },
        },
        {
          opId: 'op-sm-b',
          entityType: 'stock_movements',
          entityId: 'sm-b',
          operation: 'INSERT',
          payload: {
            id: 'sm-b',
            product_id: 'prod-1',
            delta: -1,
            reason: 'SALE',
            ref_id: 'trx-b',
            created_at: 1500,
          },
        },
      ],
    };

    await ctx.request('/sync/push', {
      method: 'POST',
      token: deviceA.token,
      body: {
        ops: [
          {
            opId: 'op-trx-a',
            entityType: 'transactions',
            entityId: 'trx-a',
            operation: 'INSERT',
            payload: {
              id: 'trx-a',
              invoice: 'INV-A1',
              total: 40000,
              paid: 40000,
              created_at: 1400,
              updated_at: 1400,
            },
          },
          {
            opId: 'op-sm-a',
            entityType: 'stock_movements',
            entityId: 'sm-a',
            operation: 'INSERT',
            payload: {
              id: 'sm-a',
              product_id: 'prod-1',
              delta: -2,
              reason: 'SALE',
              ref_id: 'trx-a',
              created_at: 1400,
            },
          },
        ],
      },
    });
    await ctx.request('/sync/push', {
      method: 'POST',
      token: deviceB.token,
      body: batchB,
    });
    // Retry exact same batch from HP B -> duplicates, no double deduction
    const retryRes = await ctx.request('/sync/push', {
      method: 'POST',
      token: deviceB.token,
      body: batchB,
    });
    expect(await retryRes.json()).toMatchObject({ duplicates: 2, applied: 0 });

    // Stale metadata update from HP A with stock: 8 must NOT clobber stock 7
    await ctx.request('/sync/push', {
      method: 'POST',
      token: deviceA.token,
      body: {
        ops: [
          {
            opId: 'op-meta-a',
            entityType: 'products',
            entityId: 'prod-1',
            operation: 'UPSERT',
            payload: {
              id: 'prod-1',
              name: 'Kopi',
              sales_price: 22000,
              stock: 8,
              unlimited: false,
              updated_at: 2000,
            },
          },
        ],
      },
    });

    const prod = await ctx.env.DB.prepare(
      'SELECT sales_price, stock FROM products WHERE id = ?',
    )
      .bind('prod-1')
      .first<{ sales_price: number; stock: number }>();
    expect(prod).toEqual({ sales_price: 22000, stock: 7 });

    const trxCount = await ctx.env.DB.prepare(
      'SELECT COUNT(*) AS cnt FROM transactions',
    ).first<{ cnt: number }>();
    expect(trxCount?.cnt).toBe(2);

    const deltaSum = await ctx.env.DB.prepare(
      'SELECT SUM(delta) AS total FROM stock_movements WHERE product_id = ?',
    )
      .bind('prod-1')
      .first<{ total: number }>();
    expect(deltaSum?.total).toBe(-3);
  });

  it('reconciles simultaneous offline variant sales on D1', async () => {
    const ctx = createContext();
    const { deviceA, deviceB } = await ctx.registerAndPair();

    await ctx.request('/sync/push', {
      method: 'POST',
      token: deviceA.token,
      body: {
        ops: [
          {
            opId: 'op-pv-prod',
            entityType: 'products',
            entityId: 'prod-v',
            operation: 'UPSERT',
            payload: {
              id: 'prod-v',
              name: 'Teh',
              has_variants: true,
              unlimited: false,
              updated_at: 1000,
            },
          },
          {
            opId: 'op-pv-var',
            entityType: 'product_variants',
            entityId: 'var-besar',
            operation: 'UPSERT',
            payload: {
              id: 'var-besar',
              parent_product_id: 'prod-v',
              name: 'Besar',
              sales_price: 25000,
              stock: 5,
              unlimited: false,
              updated_at: 1000,
            },
          },
        ],
      },
    });

    await ctx.request('/sync/push', {
      method: 'POST',
      token: deviceA.token,
      body: {
        ops: [
          {
            opId: 'op-pv-sm-a',
            entityType: 'stock_movements',
            entityId: 'sm-pv-a',
            operation: 'INSERT',
            payload: {
              id: 'sm-pv-a',
              product_id: 'prod-v',
              variant_id: 'var-besar',
              delta: -2,
              reason: 'SALE',
              created_at: 1200,
            },
          },
        ],
      },
    });
    await ctx.request('/sync/push', {
      method: 'POST',
      token: deviceB.token,
      body: {
        ops: [
          {
            opId: 'op-pv-sm-b',
            entityType: 'stock_movements',
            entityId: 'sm-pv-b',
            operation: 'INSERT',
            payload: {
              id: 'sm-pv-b',
              product_id: 'prod-v',
              variant_id: 'var-besar',
              delta: -1,
              reason: 'SALE',
              created_at: 1300,
            },
          },
        ],
      },
    });

    const variant = await ctx.env.DB.prepare(
      'SELECT stock FROM product_variants WHERE id = ?',
    )
      .bind('var-besar')
      .first<{ stock: number }>();
    expect(variant?.stock).toBe(2);
  });

  it('blocks revoked HP B from syncing while HP A keeps working', async () => {
    const ctx = createContext();
    const { deviceA, deviceB } = await ctx.registerAndPair();

    const revokeRes = await ctx.request(`/devices/${deviceB.device.id}`, {
      method: 'DELETE',
      token: deviceA.token,
    });
    expect(revokeRes.status).toBe(200);

    expect(
      (
        await ctx.request('/sync/push', {
          method: 'POST',
          token: deviceB.token,
          body: { ops: [] },
        })
      ).status,
    ).toBe(401);
    expect(
      (await ctx.request('/sync/pull?since=0', { token: deviceB.token })).status,
    ).toBe(401);

    expect(
      (
        await ctx.request('/sync/push', {
          method: 'POST',
          token: deviceA.token,
          body: { ops: [] },
        })
      ).status,
    ).toBe(200);
    expect(
      (await ctx.request('/sync/pull?since=0', { token: deviceA.token })).status,
    ).toBe(200);
  });
});
