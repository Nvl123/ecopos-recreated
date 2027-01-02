import { describe, expect, it } from 'vitest';

import { createApp } from '../src/app';
import type { Env } from '../src/types';
import { InMemoryR2Bucket } from './memory-r2';
import { InMemoryD1 } from './sqlite-d1';

const JWT_SECRET = 'test-secret-that-is-long-enough-for-hs256';
const XLSX_CONTENT_TYPE =
  'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';

// Minimal valid image headers for magic-byte validation tests.
const PNG_BYTES = new Uint8Array([
  0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a, 0x00, 0x00, 0x00, 0x0d,
]);
const JPEG_BYTES = new Uint8Array([0xff, 0xd8, 0xff, 0xe0, 0x00, 0x10]);
const WEBP_BYTES = new Uint8Array([
  0x52, 0x49, 0x46, 0x46, // RIFF
  0x24, 0x00, 0x00, 0x00,
  0x57, 0x45, 0x42, 0x50, // WEBP
]);

function createTestContext() {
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

  async function register(suffix: string) {
    const res = await app.request(
      '/auth/register',
      {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({
          storeName: `Toko ${suffix}`,
          email: `media${suffix}@example.com`,
          password: 'password123',
          deviceName: `Kasir ${suffix}`,
          platform: 'android',
        }),
      },
      env,
    );
    expect(res.status).toBe(201);
    return (await res.json()) as {
      token: string;
      store: { id: string };
    };
  }

  return { app, env, d1, r2, register };
}

describe('Media routes (/media/upload, /media/:key)', () => {
  it('rejects unauthenticated requests', async () => {
    const ctx = createTestContext();
    expect(
      (
        await ctx.app.request(
          '/media/upload',
          { method: 'POST', body: PNG_BYTES },
          ctx.env,
        )
      ).status,
    ).toBe(401);
    expect(
      (await ctx.app.request('/media/product_abc.png', {}, ctx.env)).status,
    ).toBe(401);
    expect(
      (
        await ctx.app.request(
          '/media/product_abc.png',
          { method: 'DELETE' },
          ctx.env,
        )
      ).status,
    ).toBe(401);
  });

  it('uploads and downloads PNG via multipart/form-data and JPEG/WebP via raw body', async () => {
    const ctx = createTestContext();
    const store = await ctx.register('upload');

    // Multipart PNG upload
    const form = new FormData();
    form.append('purpose', 'product');
    form.append('file', new Blob([PNG_BYTES], { type: 'image/png' }), 'p.png');
    const pngUpload = await ctx.app.request(
      '/media/upload',
      {
        method: 'POST',
        headers: { Authorization: `Bearer ${store.token}` },
        body: form,
      },
      ctx.env,
    );
    expect(pngUpload.status).toBe(201);
    const pngMeta = (await pngUpload.json()) as {
      key: string;
      url: string;
      contentType: string;
      sizeBytes: number;
    };
    expect(pngMeta.key).toMatch(/^product_[a-f0-9-]+\.png$/);
    expect(pngMeta.url).toBe(`/media/${pngMeta.key}`);
    expect(pngMeta.contentType).toBe('image/png');
    expect(pngMeta.sizeBytes).toBe(PNG_BYTES.byteLength);

    const pngGet = await ctx.app.request(
      pngMeta.url,
      { headers: { Authorization: `Bearer ${store.token}` } },
      ctx.env,
    );
    expect(pngGet.status).toBe(200);
    expect(pngGet.headers.get('Content-Type')).toBe('image/png');
    expect(new Uint8Array(await pngGet.arrayBuffer())).toEqual(PNG_BYTES);

    // Raw JPEG upload
    const jpgUpload = await ctx.app.request(
      '/media/upload?purpose=logo',
      {
        method: 'POST',
        headers: {
          Authorization: `Bearer ${store.token}`,
          'Content-Type': 'image/jpeg',
        },
        body: JPEG_BYTES,
      },
      ctx.env,
    );
    expect(jpgUpload.status).toBe(201);
    const jpgMeta = (await jpgUpload.json()) as { key: string };
    expect(jpgMeta.key).toMatch(/^logo_[a-f0-9-]+\.jpg$/);

    // Raw WebP upload
    const webpUpload = await ctx.app.request(
      '/media/upload',
      {
        method: 'POST',
        headers: {
          Authorization: `Bearer ${store.token}`,
          'Content-Type': 'image/webp',
        },
        body: WEBP_BYTES,
      },
      ctx.env,
    );
    expect(webpUpload.status).toBe(201);
    const webpMeta = (await webpUpload.json()) as { key: string; url: string };
    expect(webpMeta.key).toMatch(/^product_[a-f0-9-]+\.webp$/);
    const webpGet = await ctx.app.request(
      webpMeta.url,
      { headers: { Authorization: `Bearer ${store.token}` } },
      ctx.env,
    );
    expect(webpGet.status).toBe(200);
    expect(webpGet.headers.get('Content-Type')).toBe('image/webp');
    expect(new Uint8Array(await webpGet.arrayBuffer())).toEqual(WEBP_BYTES);
  });

  it('rejects unsupported MIME, spoofed content, empty body, and oversized payloads', async () => {
    const ctx = createTestContext();
    const store = await ctx.register('validate');

    // Unsupported MIME
    const badMime = await ctx.app.request(
      '/media/upload',
      {
        method: 'POST',
        headers: {
          Authorization: `Bearer ${store.token}`,
          'Content-Type': 'image/gif',
        },
        body: PNG_BYTES,
      },
      ctx.env,
    );
    expect(badMime.status).toBe(415);

    // Empty body
    const empty = await ctx.app.request(
      '/media/upload',
      {
        method: 'POST',
        headers: {
          Authorization: `Bearer ${store.token}`,
          'Content-Type': 'image/png',
        },
        body: new Uint8Array(0),
      },
      ctx.env,
    );
    expect(empty.status).toBe(400);

    // Spoofed magic bytes
    const spoofed = await ctx.app.request(
      '/media/upload',
      {
        method: 'POST',
        headers: {
          Authorization: `Bearer ${store.token}`,
          'Content-Type': 'image/png',
        },
        body: new Uint8Array([0x00, 0x01, 0x02, 0x03, 0x04, 0x05, 0x06, 0x07]),
      },
      ctx.env,
    );
    expect(spoofed.status).toBe(400);
    expect(await spoofed.json()).toMatchObject({
      error: 'INVALID_MEDIA_CONTENT',
    });

    // Oversized logo (> 2 MB)
    const bigLogo = new Uint8Array(2 * 1024 * 1024 + 1);
    bigLogo.set(PNG_BYTES, 0);
    const logoTooLarge = await ctx.app.request(
      '/media/upload?purpose=logo',
      {
        method: 'POST',
        headers: {
          Authorization: `Bearer ${store.token}`,
          'Content-Type': 'image/png',
        },
        body: bigLogo,
      },
      ctx.env,
    );
    expect(logoTooLarge.status).toBe(413);

    // Oversized product (> 5 MB)
    const bigProduct = new Uint8Array(5 * 1024 * 1024 + 1);
    bigProduct.set(PNG_BYTES, 0);
    const productTooLarge = await ctx.app.request(
      '/media/upload?purpose=product',
      {
        method: 'POST',
        headers: {
          Authorization: `Bearer ${store.token}`,
          'Content-Type': 'image/png',
        },
        body: bigProduct,
      },
      ctx.env,
    );
    expect(productTooLarge.status).toBe(413);
  });

  it('isolates media between stores, rejects invalid keys, and deletes cleanly', async () => {
    const ctx = createTestContext();
    const storeA = await ctx.register('a');
    const storeB = await ctx.register('b');

    const upload = await ctx.app.request(
      '/media/upload',
      {
        method: 'POST',
        headers: {
          Authorization: `Bearer ${storeA.token}`,
          'Content-Type': 'image/png',
        },
        body: PNG_BYTES,
      },
      ctx.env,
    );
    const meta = (await upload.json()) as { key: string; url: string };

    // Store B cannot read or delete Store A's media
    expect(
      (
        await ctx.app.request(meta.url, {
          headers: { Authorization: `Bearer ${storeB.token}` },
        }, ctx.env)
      ).status,
    ).toBe(404);
    expect(
      (
        await ctx.app.request(meta.url, {
          method: 'DELETE',
          headers: { Authorization: `Bearer ${storeB.token}` },
        }, ctx.env)
      ).status,
    ).toBe(404);

    // Invalid key rejected
    expect(
      (
        await ctx.app.request('/media/bad..key.txt', {
          headers: { Authorization: `Bearer ${storeA.token}` },
        }, ctx.env)
      ).status,
    ).toBe(400);

    // Store A deletes its media -> removed from both R2 and D1
    const del = await ctx.app.request(
      meta.url,
      {
        method: 'DELETE',
        headers: { Authorization: `Bearer ${storeA.token}` },
      },
      ctx.env,
    );
    expect(del.status).toBe(200);
    expect(await del.json()).toEqual({ deleted: true, key: meta.key });
    expect(ctx.r2.has(`${storeA.store.id}/${meta.key}`)).toBe(false);

    expect(
      (
        await ctx.app.request(meta.url, {
          headers: { Authorization: `Bearer ${storeA.token}` },
        }, ctx.env)
      ).status,
    ).toBe(404);
  });

  it('archives XLSX exports in R2 and serves them back only to the owning store', async () => {
    const ctx = createTestContext();
    const storeA = await ctx.register('export-a');
    const storeB = await ctx.register('export-b');
    const xlsxBytes = new Uint8Array([
      0x50,
      0x4b,
      0x03,
      0x04,
      0x14,
      0x00,
      0x06,
      0x00,
      0x08,
      0x00,
    ]);

    const unauthenticated = await ctx.app.request(
      '/exports',
      {
        method: 'POST',
        headers: { 'Content-Type': XLSX_CONTENT_TYPE },
        body: xlsxBytes,
      },
      ctx.env,
    );
    expect(unauthenticated.status).toBe(401);

    const upload = await ctx.app.request(
      '/exports',
      {
        method: 'POST',
        headers: {
          Authorization: `Bearer ${storeA.token}`,
          'Content-Type': XLSX_CONTENT_TYPE,
        },
        body: xlsxBytes,
      },
      ctx.env,
    );
    expect(upload.status).toBe(201);
    const meta = (await upload.json()) as {
      key: string;
      url: string;
      contentType: string;
      sizeBytes: number;
    };
    expect(meta.key).toMatch(/^export_[a-f0-9-]+\.xlsx$/);
    expect(meta.url).toBe(`/media/${meta.key}`);
    expect(meta.contentType).toBe(XLSX_CONTENT_TYPE);
    expect(meta.sizeBytes).toBe(xlsxBytes.byteLength);
    expect(ctx.r2.has(`${storeA.store.id}/${meta.key}`)).toBe(true);

    const download = await ctx.app.request(
      meta.url,
      { headers: { Authorization: `Bearer ${storeA.token}` } },
      ctx.env,
    );
    expect(download.status).toBe(200);
    expect(download.headers.get('Content-Type')).toBe(XLSX_CONTENT_TYPE);
    expect(new Uint8Array(await download.arrayBuffer())).toEqual(xlsxBytes);

    expect(
      (
        await ctx.app.request(
          meta.url,
          { headers: { Authorization: `Bearer ${storeB.token}` } },
          ctx.env,
        )
      ).status,
    ).toBe(404);

    const del = await ctx.app.request(
      meta.url,
      {
        method: 'DELETE',
        headers: { Authorization: `Bearer ${storeA.token}` },
      },
      ctx.env,
    );
    expect(del.status).toBe(200);
    expect(ctx.r2.has(`${storeA.store.id}/${meta.key}`)).toBe(false);
  });

  it('validates XLSX export archive MIME, content, and size', async () => {
    const ctx = createTestContext();
    const store = await ctx.register('export-validate');
    const headers = {
      Authorization: `Bearer ${store.token}`,
      'Content-Type': XLSX_CONTENT_TYPE,
    };

    const wrongMime = await ctx.app.request(
      '/exports',
      {
        method: 'POST',
        headers: {
          Authorization: `Bearer ${store.token}`,
          'Content-Type': 'application/zip',
        },
        body: new Uint8Array([0x50, 0x4b, 0x03, 0x04]),
      },
      ctx.env,
    );
    expect(wrongMime.status).toBe(415);

    const empty = await ctx.app.request(
      '/exports',
      { method: 'POST', headers, body: new Uint8Array(0) },
      ctx.env,
    );
    expect(empty.status).toBe(400);

    const spoofed = await ctx.app.request(
      '/exports',
      {
        method: 'POST',
        headers,
        body: new Uint8Array([0x00, 0x01, 0x02, 0x03, 0x04]),
      },
      ctx.env,
    );
    expect(spoofed.status).toBe(400);
    expect(await spoofed.json()).toMatchObject({
      error: 'INVALID_EXPORT_CONTENT',
    });

    const oversized = new Uint8Array(10 * 1024 * 1024 + 1);
    oversized.set([0x50, 0x4b, 0x03, 0x04], 0);
    const tooLarge = await ctx.app.request(
      '/exports',
      { method: 'POST', headers, body: oversized },
      ctx.env,
    );
    expect(tooLarge.status).toBe(413);
  });
});
