import { describe, expect, it } from 'vitest';

import { createApp } from '../src/app';
import type { Env } from '../src/types';
import { InMemoryD1 } from './sqlite-d1';

const JWT_SECRET = 'test-secret-that-is-long-enough-for-hs256';

function createTestContext(options?: { jwtSecret?: string | null }) {
  const d1 = new InMemoryD1();
  const mediaBucket = {
    list: async () => ({ objects: [], truncated: false, delimitedPrefixes: [] }),
  } as unknown as R2Bucket;

  const env: Env = {
    DB: d1.asD1Database(),
    MEDIA_BUCKET: mediaBucket,
    APP_ENV: 'test',
    API_VERSION: '0.1.0',
    SYNC_STRATEGY: 'near-realtime-v1',
    MAX_SYNC_BATCH_SIZE: '500',
  };
  if (options?.jwtSecret !== null) {
    env.JWT_SECRET = options?.jwtSecret ?? JWT_SECRET;
  }

  const app = createApp();

  return {
    app,
    env,
    d1,
    async request(
      path: string,
      options2?: {
        method?: string;
        body?: unknown;
        token?: string;
      },
    ) {
      const headers: Record<string, string> = {};
      if (options2?.body !== undefined) {
        headers['Content-Type'] = 'application/json';
      }
      if (options2?.token) {
        headers.Authorization = `Bearer ${options2.token}`;
      }
      return app.request(
        path,
        {
          method: options2?.method ?? 'GET',
          headers,
          body:
            options2?.body === undefined
              ? undefined
              : JSON.stringify(options2.body),
        },
        env,
      );
    },
  };
}

async function registerStore(
  ctx: ReturnType<typeof createTestContext>,
  suffix = '1',
  overrides?: Partial<Record<string, unknown>>,
) {
  const res = await ctx.request('/auth/register', {
    method: 'POST',
    body: {
      storeName: `Toko ${suffix}`,
      email: `toko${suffix}@example.com`,
      password: 'rahasia123',
      deviceName: `Kasir ${suffix}`,
      platform: 'android',
      ...overrides,
    },
  });
  expect(res.status).toBe(201);
  return (await res.json()) as {
    token: string;
    store: { id: string; name: string; email: string; createdAt: number };
    device: {
      id: string;
      storeId: string;
      name: string;
      platform: string;
      createdAt: number;
      revokedAt: number | null;
      lastSyncAt: number | null;
    };
  };
}

describe('Auth & pairing routes', () => {
  it('registers a store with its first device and hashed credentials', async () => {
    const ctx = createTestContext();
    const res = await ctx.request('/auth/register', {
      method: 'POST',
      body: {
        storeName: 'Toko Maju',
        email: 'Owner@Example.COM ',
        password: 'rahasia123',
        deviceName: 'HP Kasir 1',
        platform: 'Android',
      },
    });
    expect(res.status).toBe(201);
    const body = (await res.json()) as {
      token: string;
      store: { id: string; name: string; email: string; createdAt: number };
      device: { id: string; storeId: string; name: string; platform: string };
    };
    expect(body.token.split('.')).toHaveLength(3);
    expect(body.store).toMatchObject({
      name: 'Toko Maju',
      email: 'owner@example.com',
    });
    expect(body.device).toMatchObject({
      storeId: body.store.id,
      name: 'HP Kasir 1',
      platform: 'android',
    });

    const storeRow = await ctx.env.DB.prepare(
      'SELECT password_hash FROM stores WHERE id = ?',
    )
      .bind(body.store.id)
      .first<{ password_hash: string }>();
    expect(storeRow?.password_hash).toMatch(/^pbkdf2\$100000\$/);
    expect(storeRow?.password_hash).not.toContain('rahasia123');

    const deviceRow = await ctx.env.DB.prepare(
      'SELECT token_hash FROM devices WHERE id = ?',
    )
      .bind(body.device.id)
      .first<{ token_hash: string }>();
    expect(deviceRow?.token_hash).toBeTruthy();
    expect(deviceRow?.token_hash).not.toBe(body.token);
  });

  it('rejects duplicate email, invalid payloads, and missing secret', async () => {
    const ctx = createTestContext();
    await registerStore(ctx, '1');
    const duplicate = await ctx.request('/auth/register', {
      method: 'POST',
      body: {
        storeName: 'Toko Lain',
        email: 'toko1@example.com',
        password: 'rahasia123',
      },
    });
    expect(duplicate.status).toBe(409);
    expect(await duplicate.json()).toMatchObject({ error: 'EMAIL_TAKEN' });

    const invalid = await ctx.request('/auth/register', {
      method: 'POST',
      body: { storeName: '', email: 'bukan-email', password: '123' },
    });
    expect(invalid.status).toBe(400);
    expect(await invalid.json()).toMatchObject({ error: 'VALIDATION_ERROR' });

    const badJson = await ctx.app.request(
      '/auth/register',
      {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: '{invalid',
      },
      ctx.env,
    );
    expect(badJson.status).toBe(400);

    const noSecret = createTestContext({ jwtSecret: null });
    const config = await noSecret.request('/auth/register', {
      method: 'POST',
      body: {
        storeName: 'Toko',
        email: 'toko@example.com',
        password: 'rahasia123',
      },
    });
    expect(config.status).toBe(500);
    expect(await config.json()).toMatchObject({ error: 'CONFIG_ERROR' });
  });

  it('logs in with email/password and attaches a new device to the same store', async () => {
    const ctx = createTestContext();
    const registered = await registerStore(ctx, 'login');

    const wrong = await ctx.request('/auth/login', {
      method: 'POST',
      body: { email: registered.store.email, password: 'salah-sekali' },
    });
    expect(wrong.status).toBe(401);
    expect(await wrong.json()).toMatchObject({ error: 'INVALID_CREDENTIALS' });

    const unknown = await ctx.request('/auth/login', {
      method: 'POST',
      body: { email: 'tidakada@example.com', password: 'rahasia123' },
    });
    expect(unknown.status).toBe(401);

    const res = await ctx.request('/auth/login', {
      method: 'POST',
      body: {
        email: registered.store.email.toUpperCase(),
        password: 'rahasia123',
        deviceName: 'Tablet Kasir',
        platform: 'android',
      },
    });
    expect(res.status).toBe(200);
    const login = (await res.json()) as typeof registered;
    expect(login.store.id).toBe(registered.store.id);
    expect(login.device.storeId).toBe(registered.store.id);
    expect(login.device.id).not.toBe(registered.device.id);
    expect(login.device.name).toBe('Tablet Kasir');
    expect(login.token).not.toBe(registered.token);
  });

  it('validates session tokens on /auth/me and invalidates revoked devices', async () => {
    const ctx = createTestContext();
    const registered = await registerStore(ctx, 'me');

    const me = await ctx.request('/auth/me', { token: registered.token });
    expect(me.status).toBe(200);
    expect(await me.json()).toMatchObject({
      store: { id: registered.store.id, email: registered.store.email },
      device: { id: registered.device.id, name: 'Kasir me' },
    });

    const missing = await ctx.request('/auth/me');
    expect(missing.status).toBe(401);

    const tampered = await ctx.request('/auth/me', {
      token: `${registered.token.slice(0, -2)}xx`,
    });
    expect(tampered.status).toBe(401);

    const logout = await ctx.request('/auth/logout', {
      method: 'POST',
      token: registered.token,
    });
    expect(logout.status).toBe(200);
    expect(await logout.json()).toEqual({ success: true });

    const afterLogout = await ctx.request('/auth/me', {
      token: registered.token,
    });
    expect(afterLogout.status).toBe(401);
  });

  it('creates pairing codes and pairs a new device into the same store', async () => {
    const ctx = createTestContext();
    const owner = await registerStore(ctx, 'pair');

    const createCode = await ctx.request('/devices/pairing-codes', {
      method: 'POST',
      token: owner.token,
      body: { expiresInMinutes: 15 },
    });
    expect(createCode.status).toBe(201);
    const codeBody = (await createCode.json()) as {
      code: string;
      expiresAt: number;
      expiresInMinutes: number;
    };
    expect(codeBody.code).toMatch(/^[A-Z2-9]{6}$/);
    expect(codeBody.expiresInMinutes).toBe(15);
    expect(codeBody.expiresAt).toBeGreaterThan(Date.now());

    const invalidMinutes = await ctx.request('/devices/pairing-codes', {
      method: 'POST',
      token: owner.token,
      body: { expiresInMinutes: 0 },
    });
    expect(invalidMinutes.status).toBe(400);

    const pair = await ctx.request('/devices/pair', {
      method: 'POST',
      body: {
        code: ` ${codeBody.code.toLowerCase()} `,
        name: 'HP Kasir Baru',
        platform: 'android',
      },
    });
    expect(pair.status).toBe(201);
    const paired = (await pair.json()) as typeof owner;
    expect(paired.store.id).toBe(owner.store.id);
    expect(paired.device.storeId).toBe(owner.store.id);
    expect(paired.device.id).not.toBe(owner.device.id);
    expect(paired.device.name).toBe('HP Kasir Baru');

    const pairedMe = await ctx.request('/auth/me', { token: paired.token });
    expect(pairedMe.status).toBe(200);
    expect(await pairedMe.json()).toMatchObject({
      store: { id: owner.store.id },
      device: { id: paired.device.id },
    });

    const reuse = await ctx.request('/devices/pair', {
      method: 'POST',
      body: { code: codeBody.code, name: 'HP Lain' },
    });
    expect(reuse.status).toBe(409);
    expect(await reuse.json()).toMatchObject({ error: 'PAIRING_CODE_USED' });

    const unknown = await ctx.request('/devices/pair', {
      method: 'POST',
      body: { code: 'ZZZZZZ' },
    });
    expect(unknown.status).toBe(404);
    expect(await unknown.json()).toMatchObject({
      error: 'PAIRING_CODE_NOT_FOUND',
    });
  });

  it('rejects expired pairing codes', async () => {
    const ctx = createTestContext();
    const owner = await registerStore(ctx, 'expired');
    const createCode = await ctx.request('/devices/pairing-codes', {
      method: 'POST',
      token: owner.token,
      body: {},
    });
    const { code } = (await createCode.json()) as { code: string };

    await ctx.env.DB.prepare(
      'UPDATE pairing_codes SET expires_at = ? WHERE code = ?',
    )
      .bind(Date.now() - 1_000, code)
      .run();

    const pair = await ctx.request('/devices/pair', {
      method: 'POST',
      body: { code, name: 'HP Terlambat' },
    });
    expect(pair.status).toBe(410);
    expect(await pair.json()).toMatchObject({
      error: 'PAIRING_CODE_EXPIRED',
    });
  });

  it('lists devices for the store and revokes another device', async () => {
    const ctx = createTestContext();
    const owner = await registerStore(ctx, 'list');
    const login = await ctx.request('/auth/login', {
      method: 'POST',
      body: {
        email: owner.store.email,
        password: 'rahasia123',
        deviceName: 'Kasir Kedua',
      },
    });
    const second = (await login.json()) as typeof owner;

    const list = await ctx.request('/devices', { token: owner.token });
    expect(list.status).toBe(200);
    const { devices } = (await list.json()) as {
      devices: Array<{
        id: string;
        storeId: string;
        name: string;
        isCurrent: boolean;
        revokedAt: number | null;
      }>;
    };
    expect(devices).toHaveLength(2);
    const ownerEntry = devices.find((d) => d.id === owner.device.id);
    const secondEntry = devices.find((d) => d.id === second.device.id);
    expect(ownerEntry).toMatchObject({ isCurrent: true, revokedAt: null });
    expect(secondEntry).toMatchObject({ isCurrent: false, revokedAt: null });
    expect(devices.every((d) => d.storeId === owner.store.id)).toBe(true);

    const revoke = await ctx.request(`/devices/${second.device.id}`, {
      method: 'DELETE',
      token: owner.token,
    });
    expect(revoke.status).toBe(200);
    const revokedBody = (await revoke.json()) as {
      device: { id: string; revokedAt: number | null; isCurrent: boolean };
    };
    expect(revokedBody.device.id).toBe(second.device.id);
    expect(revokedBody.device.revokedAt).toEqual(expect.any(Number));
    expect(revokedBody.device.isCurrent).toBe(false);

    const secondMe = await ctx.request('/auth/me', {
      token: second.token,
    });
    expect(secondMe.status).toBe(401);

    const listAfter = await ctx.request('/devices', { token: owner.token });
    const after = (await listAfter.json()) as {
      devices: Array<{ id: string; revokedAt: number | null }>;
    };
    expect(
      after.devices.find((d) => d.id === second.device.id)?.revokedAt,
    ).toEqual(expect.any(Number));

    const missing = await ctx.request('/devices/tidak-ada', {
      method: 'DELETE',
      token: owner.token,
    });
    expect(missing.status).toBe(404);
  });

  it('isolates devices and pairing codes between stores', async () => {
    const ctx = createTestContext();
    const storeA = await registerStore(ctx, 'a');
    const storeB = await registerStore(ctx, 'b');

    const createCode = await ctx.request('/devices/pairing-codes', {
      method: 'POST',
      token: storeA.token,
      body: {},
    });
    const { code } = (await createCode.json()) as { code: string };
    const pair = await ctx.request('/devices/pair', {
      method: 'POST',
      body: { code, name: 'Kasir Toko A' },
    });
    const paired = (await pair.json()) as typeof storeA;
    expect(paired.store.id).toBe(storeA.store.id);
    expect(paired.store.id).not.toBe(storeB.store.id);

    const revokeOtherStore = await ctx.request(
      `/devices/${storeB.device.id}`,
      { method: 'DELETE', token: storeA.token },
    );
    expect(revokeOtherStore.status).toBe(404);
  });
});
