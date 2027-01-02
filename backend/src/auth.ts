import { Hono } from 'hono';
import type { Context, MiddlewareHandler } from 'hono';

import {
  generatePairingCode,
  hashPassword,
  sha256Base64Url,
  signSessionToken,
  verifyPassword,
  verifySessionToken,
} from './lib/crypto';
import type { AppEnv, AuthContext } from './types';

const SESSION_TTL_SECONDS = 60 * 60 * 24 * 30; // 30 hari
const DEFAULT_PAIRING_MINUTES = 10;
const MAX_PAIRING_MINUTES = 60;
const EMAIL_PATTERN = /^[^\s@]+@[^\s@]+\.[^\s@]+$/;

interface StoreRow {
  id: string;
  name: string;
  email: string;
  password_hash: string;
  created_at: number;
  updated_at: number;
}

interface DeviceRow {
  id: string;
  store_id: string;
  name: string;
  platform: string;
  token_hash: string;
  last_sync_at: number | null;
  created_at: number;
  revoked_at: number | null;
}

interface AuthLookupRow extends DeviceRow {
  store_name: string;
  store_email: string;
  store_created_at: number;
}

interface PairingCodeRow {
  code: string;
  store_id: string;
  expires_at: number;
  used_at: number | null;
  store_name: string;
  store_email: string;
  store_created_at: number;
}

export function serializeStore(row: {
  id: string;
  name: string;
  email: string;
  created_at: number;
}) {
  return {
    id: row.id,
    name: row.name,
    email: row.email,
    createdAt: row.created_at,
  };
}

export function serializeDevice(row: {
  id: string;
  store_id: string;
  name: string;
  platform: string;
  last_sync_at: number | null;
  created_at: number;
  revoked_at: number | null;
}) {
  return {
    id: row.id,
    storeId: row.store_id,
    name: row.name,
    platform: row.platform,
    lastSyncAt: row.last_sync_at,
    createdAt: row.created_at,
    revokedAt: row.revoked_at,
  };
}

function configError(c: Context<AppEnv>) {
  return c.json(
    {
      error: 'CONFIG_ERROR',
      message: 'JWT_SECRET belum dikonfigurasi pada server.',
    },
    500,
  );
}

function unauthorized(c: Context<AppEnv>, message?: string) {
  return c.json(
    {
      error: 'UNAUTHORIZED',
      message: message ?? 'Token sesi tidak valid atau sudah kedaluwarsa.',
    },
    401,
  );
}

function validationError(c: Context<AppEnv>, message: string) {
  return c.json({ error: 'VALIDATION_ERROR', message }, 400);
}

async function readJsonObject(
  c: Context<AppEnv>,
): Promise<Record<string, unknown> | null> {
  try {
    const body = (await c.req.json()) as unknown;
    if (body == null || typeof body !== 'object' || Array.isArray(body)) {
      return null;
    }
    return body as Record<string, unknown>;
  } catch {
    return null;
  }
}

function trimmedString(value: unknown, fallback = ''): string {
  return typeof value === 'string' ? value.trim() : fallback;
}

function normalizeEmail(value: unknown): string {
  return trimmedString(value).toLowerCase();
}

function normalizePlatform(value: unknown): string {
  const platform = trimmedString(value, 'android').toLowerCase();
  return platform.length > 0 && platform.length <= 32 ? platform : 'android';
}

function normalizeDeviceName(value: unknown): string {
  const name = trimmedString(value, 'Perangkat Kasir');
  return name.length > 0 && name.length <= 80 ? name : 'Perangkat Kasir';
}

function isUniqueConstraintError(error: unknown): boolean {
  const message = error instanceof Error ? error.message : String(error);
  return message.toLowerCase().includes('unique');
}

async function issueToken(
  storeId: string,
  deviceId: string,
  secret: string,
): Promise<{ token: string; tokenHash: string }> {
  const nowSeconds = Math.floor(Date.now() / 1000);
  const token = await signSessionToken(
    {
      sub: storeId,
      did: deviceId,
      iat: nowSeconds,
      exp: nowSeconds + SESSION_TTL_SECONDS,
    },
    secret,
  );
  return { token, tokenHash: await sha256Base64Url(token) };
}

/** Middleware: validasi Bearer token + pastikan perangkat belum di-revoke. */
export const requireAuth: MiddlewareHandler<AppEnv> = async (c, next) => {
  const secret = c.env.JWT_SECRET?.trim();
  if (!secret) return configError(c);

  const authorization = c.req.header('Authorization') ?? '';
  const match = /^Bearer\s+(.+)$/i.exec(authorization.trim());
  if (!match) return unauthorized(c);

  const token = match[1].trim();
  const payload = await verifySessionToken(token, secret);
  if (!payload) return unauthorized(c);

  const tokenHash = await sha256Base64Url(token);
  const row = await c.env.DB.prepare(
    `SELECT d.id, d.store_id, d.name, d.platform, d.token_hash, d.last_sync_at,
            d.created_at, d.revoked_at,
            s.name AS store_name, s.email AS store_email,
            s.created_at AS store_created_at
       FROM devices d
       JOIN stores s ON s.id = d.store_id
      WHERE d.id = ? AND d.store_id = ?`,
  )
    .bind(payload.did, payload.sub)
    .first<AuthLookupRow>();

  if (!row || row.revoked_at !== null || row.token_hash !== tokenHash) {
    return unauthorized(c);
  }

  const auth: AuthContext = {
    storeId: row.store_id,
    storeName: row.store_name,
    storeEmail: row.store_email,
    storeCreatedAt: row.store_created_at,
    deviceId: row.id,
    deviceName: row.name,
    platform: row.platform,
    lastSyncAt: row.last_sync_at,
    deviceCreatedAt: row.created_at,
  };
  c.set('auth', auth);
  await next();
};

export function createAuthRoutes() {
  const routes = new Hono<AppEnv>();

  routes.post('/auth/register', async (c) => {
    const secret = c.env.JWT_SECRET?.trim();
    if (!secret) return configError(c);

    const body = await readJsonObject(c);
    if (!body) return validationError(c, 'Body JSON tidak valid.');

    const storeName = trimmedString(body.storeName);
    const email = normalizeEmail(body.email);
    const password = typeof body.password === 'string' ? body.password : '';
    const deviceName = normalizeDeviceName(body.deviceName);
    const platform = normalizePlatform(body.platform);

    if (storeName.length < 2 || storeName.length > 100) {
      return validationError(c, 'Nama toko wajib diisi (2–100 karakter).');
    }
    if (!EMAIL_PATTERN.test(email) || email.length > 254) {
      return validationError(c, 'Format email tidak valid.');
    }
    if (password.length < 8 || password.length > 200) {
      return validationError(c, 'Kata sandi minimal 8 karakter.');
    }

    const existing = await c.env.DB.prepare(
      'SELECT id FROM stores WHERE email = ?',
    )
      .bind(email)
      .first<{ id: string }>();
    if (existing) {
      return c.json(
        {
          error: 'EMAIL_TAKEN',
          message: 'Email sudah terdaftar. Silakan masuk.',
        },
        409,
      );
    }

    const now = Date.now();
    const storeId = crypto.randomUUID();
    const deviceId = crypto.randomUUID();
    const passwordHash = await hashPassword(password);
    const { token, tokenHash } = await issueToken(storeId, deviceId, secret);

    try {
      await c.env.DB.batch([
        c.env.DB.prepare(
          `INSERT INTO stores (id, name, email, password_hash, created_at, updated_at)
           VALUES (?, ?, ?, ?, ?, ?)`,
        ).bind(storeId, storeName, email, passwordHash, now, now),
        c.env.DB.prepare(
          `INSERT INTO devices (id, store_id, name, platform, token_hash, last_sync_at, created_at, revoked_at)
           VALUES (?, ?, ?, ?, ?, NULL, ?, NULL)`,
        ).bind(deviceId, storeId, deviceName, platform, tokenHash, now),
      ]);
    } catch (error) {
      if (isUniqueConstraintError(error)) {
        return c.json(
          {
            error: 'EMAIL_TAKEN',
            message: 'Email sudah terdaftar. Silakan masuk.',
          },
          409,
        );
      }
      throw error;
    }

    return c.json(
      {
        token,
        store: { id: storeId, name: storeName, email, createdAt: now },
        device: serializeDevice({
          id: deviceId,
          store_id: storeId,
          name: deviceName,
          platform,
          last_sync_at: null,
          created_at: now,
          revoked_at: null,
        }),
      },
      201,
    );
  });

  routes.post('/auth/login', async (c) => {
    const secret = c.env.JWT_SECRET?.trim();
    if (!secret) return configError(c);

    const body = await readJsonObject(c);
    if (!body) return validationError(c, 'Body JSON tidak valid.');

    const email = normalizeEmail(body.email);
    const password = typeof body.password === 'string' ? body.password : '';
    const deviceName = normalizeDeviceName(body.deviceName);
    const platform = normalizePlatform(body.platform);

    if (!EMAIL_PATTERN.test(email) || password.length === 0) {
      return validationError(c, 'Email dan kata sandi wajib diisi.');
    }

    const store = await c.env.DB.prepare(
      `SELECT id, name, email, password_hash, created_at, updated_at
         FROM stores WHERE email = ?`,
    )
      .bind(email)
      .first<StoreRow>();

    if (!store || !(await verifyPassword(password, store.password_hash))) {
      return c.json(
        {
          error: 'INVALID_CREDENTIALS',
          message: 'Email atau kata sandi salah.',
        },
        401,
      );
    }

    const now = Date.now();
    const deviceId = crypto.randomUUID();
    const { token, tokenHash } = await issueToken(store.id, deviceId, secret);

    await c.env.DB.prepare(
      `INSERT INTO devices (id, store_id, name, platform, token_hash, last_sync_at, created_at, revoked_at)
       VALUES (?, ?, ?, ?, ?, NULL, ?, NULL)`,
    )
      .bind(deviceId, store.id, deviceName, platform, tokenHash, now)
      .run();

    return c.json({
      token,
      store: serializeStore(store),
      device: serializeDevice({
        id: deviceId,
        store_id: store.id,
        name: deviceName,
        platform,
        last_sync_at: null,
        created_at: now,
        revoked_at: null,
      }),
    });
  });

  routes.get('/auth/me', requireAuth, (c) => {
    const auth = c.get('auth');
    return c.json({
      store: {
        id: auth.storeId,
        name: auth.storeName,
        email: auth.storeEmail,
        createdAt: auth.storeCreatedAt,
      },
      device: {
        id: auth.deviceId,
        storeId: auth.storeId,
        name: auth.deviceName,
        platform: auth.platform,
        lastSyncAt: auth.lastSyncAt,
        createdAt: auth.deviceCreatedAt,
        revokedAt: null,
      },
    });
  });

  routes.post('/auth/logout', requireAuth, async (c) => {
    const auth = c.get('auth');
    await c.env.DB.prepare(
      'UPDATE devices SET revoked_at = ? WHERE id = ? AND revoked_at IS NULL',
    )
      .bind(Date.now(), auth.deviceId)
      .run();
    return c.json({ success: true });
  });

  routes.post('/devices/pairing-codes', requireAuth, async (c) => {
    const auth = c.get('auth');
    const body = (await readJsonObject(c)) ?? {};
    const rawMinutes = body.expiresInMinutes;
    let minutes = DEFAULT_PAIRING_MINUTES;
    if (rawMinutes !== undefined && rawMinutes !== null) {
      if (
        typeof rawMinutes !== 'number' ||
        !Number.isFinite(rawMinutes) ||
        rawMinutes <= 0
      ) {
        return validationError(c, 'Masa berlaku kode tidak valid.');
      }
      minutes = Math.min(Math.max(Math.floor(rawMinutes), 1), MAX_PAIRING_MINUTES);
    }

    let code = '';
    for (let attempt = 0; attempt < 5; attempt += 1) {
      const candidate = generatePairingCode(6);
      const exists = await c.env.DB.prepare(
        'SELECT code FROM pairing_codes WHERE code = ?',
      )
        .bind(candidate)
        .first<{ code: string }>();
      if (!exists) {
        code = candidate;
        break;
      }
    }
    if (!code) {
      return c.json(
        {
          error: 'PAIRING_CODE_FAILED',
          message: 'Gagal membuat kode pairing. Coba lagi.',
        },
        500,
      );
    }

    const now = Date.now();
    const expiresAt = now + minutes * 60_000;
    await c.env.DB.prepare(
      `INSERT INTO pairing_codes
        (code, store_id, created_by_device_id, expires_at, used_at, used_by_device_id, created_at)
       VALUES (?, ?, ?, ?, NULL, NULL, ?)`,
    )
      .bind(code, auth.storeId, auth.deviceId, expiresAt, now)
      .run();

    return c.json({ code, expiresAt, expiresInMinutes: minutes }, 201);
  });

  routes.post('/devices/pair', async (c) => {
    const secret = c.env.JWT_SECRET?.trim();
    if (!secret) return configError(c);

    const body = await readJsonObject(c);
    if (!body) return validationError(c, 'Body JSON tidak valid.');

    const code = trimmedString(body.code).toUpperCase().replace(/\s+/g, '');
    if (code.length < 4 || code.length > 16) {
      return validationError(c, 'Kode pairing tidak valid.');
    }
    const deviceName = normalizeDeviceName(body.name);
    const platform = normalizePlatform(body.platform);

    const pairing = await c.env.DB.prepare(
      `SELECT pc.code, pc.store_id, pc.expires_at, pc.used_at,
              s.name AS store_name, s.email AS store_email,
              s.created_at AS store_created_at
         FROM pairing_codes pc
         JOIN stores s ON s.id = pc.store_id
        WHERE pc.code = ?`,
    )
      .bind(code)
      .first<PairingCodeRow>();

    if (!pairing) {
      return c.json(
        {
          error: 'PAIRING_CODE_NOT_FOUND',
          message: 'Kode pairing tidak ditemukan.',
        },
        404,
      );
    }

    const now = Date.now();
    if (pairing.used_at !== null) {
      return c.json(
        {
          error: 'PAIRING_CODE_USED',
          message: 'Kode pairing sudah pernah dipakai.',
        },
        409,
      );
    }
    if (pairing.expires_at <= now) {
      return c.json(
        {
          error: 'PAIRING_CODE_EXPIRED',
          message: 'Kode pairing sudah kedaluwarsa. Buat kode baru.',
        },
        410,
      );
    }

    const deviceId = crypto.randomUUID();
    const { token, tokenHash } = await issueToken(
      pairing.store_id,
      deviceId,
      secret,
    );

    const consumed = await c.env.DB.prepare(
      `UPDATE pairing_codes
          SET used_at = ?, used_by_device_id = ?
        WHERE code = ? AND used_at IS NULL AND expires_at > ?`,
    )
      .bind(now, deviceId, code, now)
      .run();
    if (!consumed.meta.changes || consumed.meta.changes < 1) {
      return c.json(
        {
          error: 'PAIRING_CODE_USED',
          message: 'Kode pairing sudah tidak berlaku.',
        },
        409,
      );
    }

    await c.env.DB.prepare(
      `INSERT INTO devices (id, store_id, name, platform, token_hash, last_sync_at, created_at, revoked_at)
       VALUES (?, ?, ?, ?, ?, NULL, ?, NULL)`,
    )
      .bind(
        deviceId,
        pairing.store_id,
        deviceName,
        platform,
        tokenHash,
        now,
      )
      .run();

    return c.json(
      {
        token,
        store: {
          id: pairing.store_id,
          name: pairing.store_name,
          email: pairing.store_email,
          createdAt: pairing.store_created_at,
        },
        device: serializeDevice({
          id: deviceId,
          store_id: pairing.store_id,
          name: deviceName,
          platform,
          last_sync_at: null,
          created_at: now,
          revoked_at: null,
        }),
      },
      201,
    );
  });

  routes.get('/devices', requireAuth, async (c) => {
    const auth = c.get('auth');
    const result = await c.env.DB.prepare(
      `SELECT id, store_id, name, platform, last_sync_at, created_at, revoked_at
         FROM devices
        WHERE store_id = ?
        ORDER BY CASE WHEN revoked_at IS NULL THEN 0 ELSE 1 END, created_at DESC`,
    )
      .bind(auth.storeId)
      .all<DeviceRow>();

    const devices = (result.results ?? []).map((row) => ({
      ...serializeDevice(row),
      isCurrent: row.id === auth.deviceId,
    }));
    return c.json({ devices });
  });

  routes.delete('/devices/:id', requireAuth, async (c) => {
    const auth = c.get('auth');
    const deviceId = c.req.param('id');
    const device = await c.env.DB.prepare(
      `SELECT id, store_id, name, platform, last_sync_at, created_at, revoked_at
         FROM devices
        WHERE id = ? AND store_id = ?`,
    )
      .bind(deviceId, auth.storeId)
      .first<DeviceRow>();

    if (!device) {
      return c.json(
        {
          error: 'DEVICE_NOT_FOUND',
          message: 'Perangkat tidak ditemukan pada toko ini.',
        },
        404,
      );
    }

    let revokedAt = device.revoked_at;
    if (revokedAt === null) {
      revokedAt = Date.now();
      await c.env.DB.prepare(
        'UPDATE devices SET revoked_at = ? WHERE id = ? AND store_id = ? AND revoked_at IS NULL',
      )
        .bind(revokedAt, deviceId, auth.storeId)
        .run();
    }

    return c.json({
      device: {
        ...serializeDevice({ ...device, revoked_at: revokedAt }),
        isCurrent: device.id === auth.deviceId,
      },
    });
  });

  return routes;
}
