import { describe, expect, it } from 'vitest';

import { createApp } from '../src/app';
import type { Env } from '../src/types';

function createMockEnv(options?: {
  d1Fail?: boolean;
  r2Fail?: boolean;
}): Env {
  const db = {
    prepare: () => ({
      first: async () => {
        if (options?.d1Fail) {
          throw new Error('D1 unavailable');
        }
        return { ok: 1 };
      },
    }),
  } as unknown as D1Database;

  const mediaBucket = {
    list: async () => {
      if (options?.r2Fail) {
        throw new Error('R2 unavailable');
      }
      return { objects: [], truncated: false, delimitedPrefixes: [] };
    },
  } as unknown as R2Bucket;

  return {
    DB: db,
    MEDIA_BUCKET: mediaBucket,
    APP_ENV: 'test',
    API_VERSION: '0.1.0',
    SYNC_STRATEGY: 'near-realtime-v1',
    MAX_SYNC_BATCH_SIZE: '500',
  };
}

describe('ecopos-api worker', () => {
  it('GET / returns service metadata', async () => {
    const app = createApp();
    const res = await app.request('/', {}, createMockEnv());
    expect(res.status).toBe(200);
    expect(await res.json()).toEqual({
      service: 'ecopos-api',
      status: 'ok',
      env: 'test',
      version: '0.1.0',
      syncStrategy: 'near-realtime-v1',
    });
  });

  it('GET /health returns 200 when D1 and R2 bindings succeed', async () => {
    const app = createApp();
    const res = await app.request('/health', {}, createMockEnv());
    expect(res.status).toBe(200);
    expect(await res.json()).toEqual({
      service: 'ecopos-api',
      status: 'ok',
      bindings: { d1: 'ok', r2: 'ok' },
    });
  });

  it('GET /health returns 503 when D1 binding fails', async () => {
    const app = createApp();
    const res = await app.request(
      '/health',
      {},
      createMockEnv({ d1Fail: true }),
    );
    expect(res.status).toBe(503);
    expect(await res.json()).toEqual({
      service: 'ecopos-api',
      status: 'degraded',
      bindings: { d1: 'error', r2: 'ok' },
    });
  });

  it('GET /health returns 503 when R2 binding fails', async () => {
    const app = createApp();
    const res = await app.request(
      '/health',
      {},
      createMockEnv({ r2Fail: true }),
    );
    expect(res.status).toBe(503);
    expect(await res.json()).toEqual({
      service: 'ecopos-api',
      status: 'degraded',
      bindings: { d1: 'ok', r2: 'error' },
    });
  });

  it('returns 404 JSON on unknown route', async () => {
    const app = createApp();
    const res = await app.request('/unknown-endpoint', {}, createMockEnv());
    expect(res.status).toBe(404);
    expect(await res.json()).toEqual({
      error: 'NOT_FOUND',
      message: 'Route not found: GET /unknown-endpoint',
    });
  });
});
