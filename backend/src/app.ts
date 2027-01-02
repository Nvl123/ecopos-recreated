import { Hono } from 'hono';
import { cors } from 'hono/cors';

import { createAuthRoutes } from './auth';
import { createMediaRoutes } from './media';
import { createSyncRoutes } from './sync';
import type { AppEnv } from './types';

export function createApp() {
  const app = new Hono<AppEnv>();

  app.use('*', cors());
  app.route('/', createAuthRoutes());
  app.route('/', createSyncRoutes());
  app.route('/', createMediaRoutes());

  app.get('/', (c) => {
    return c.json({
      service: 'ecopos-api',
      status: 'ok',
      env: c.env.APP_ENV,
      version: c.env.API_VERSION,
      syncStrategy: c.env.SYNC_STRATEGY,
    });
  });

  app.get('/health', async (c) => {
    let d1: 'ok' | 'error' = 'error';
    let r2: 'ok' | 'error' = 'error';

    try {
      const row = await c.env.DB.prepare('SELECT 1 AS ok').first<{
        ok: number;
      }>();
      if (row?.ok === 1) {
        d1 = 'ok';
      }
    } catch {
      d1 = 'error';
    }

    try {
      await c.env.MEDIA_BUCKET.list({ limit: 1 });
      r2 = 'ok';
    } catch {
      r2 = 'error';
    }

    const healthy = d1 === 'ok' && r2 === 'ok';
    return c.json(
      {
        service: 'ecopos-api',
        status: healthy ? 'ok' : 'degraded',
        bindings: { d1, r2 },
      },
      healthy ? 200 : 503,
    );
  });

  app.notFound((c) => {
    return c.json(
      {
        error: 'NOT_FOUND',
        message: `Route not found: ${c.req.method} ${c.req.path}`,
      },
      404,
    );
  });

  app.onError((err, c) => {
    console.error('Unhandled worker error:', err);
    return c.json(
      {
        error: 'INTERNAL_ERROR',
        message: 'Terjadi kesalahan pada server.',
      },
      500,
    );
  });

  return app;
}
