import { Hono } from 'hono';

import { requireAuth } from './auth';
import type { AppEnv } from './types';

const ALLOWED_MEDIA_TYPES: Record<string, string> = {
  'image/jpeg': 'jpg',
  'image/png': 'png',
  'image/webp': 'webp',
};

const XLSX_CONTENT_TYPE =
  'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';

const ALLOWED_PURPOSES = new Set(['product', 'logo', 'general']);
const MEDIA_KEY_PATTERN = /^[a-z0-9_-]+\.(jpg|png|webp|xlsx)$/i;
const MAX_LOGO_BYTES = 2 * 1024 * 1024; // 2 MB
const MAX_MEDIA_BYTES = 5 * 1024 * 1024; // 5 MB
const MAX_EXPORT_BYTES = 10 * 1024 * 1024; // 10 MB

interface MediaObjectRow {
  key: string;
  store_id: string;
  content_type: string;
  size_bytes: number;
}

function hasValidMagicBytes(bytes: Uint8Array, contentType: string): boolean {
  if (contentType === 'image/jpeg') {
    return (
      bytes.byteLength >= 3 &&
      bytes[0] === 0xff &&
      bytes[1] === 0xd8 &&
      bytes[2] === 0xff
    );
  }
  if (contentType === 'image/png') {
    return (
      bytes.byteLength >= 8 &&
      bytes[0] === 0x89 &&
      bytes[1] === 0x50 &&
      bytes[2] === 0x4e &&
      bytes[3] === 0x47 &&
      bytes[4] === 0x0d &&
      bytes[5] === 0x0a &&
      bytes[6] === 0x1a &&
      bytes[7] === 0x0a
    );
  }
  if (contentType === 'image/webp') {
    return (
      bytes.byteLength >= 12 &&
      bytes[0] === 0x52 && // R
      bytes[1] === 0x49 && // I
      bytes[2] === 0x46 && // F
      bytes[3] === 0x46 && // F
      bytes[8] === 0x57 && // W
      bytes[9] === 0x45 && // E
      bytes[10] === 0x42 && // B
      bytes[11] === 0x50 // P
    );
  }
  return false;
}

function hasValidXlsxHeader(bytes: Uint8Array): boolean {
  // .xlsx is a ZIP archive; an empty/invalid file will not start with PK\x03\x04.
  return (
    bytes.byteLength >= 4 &&
    bytes[0] === 0x50 && // P
    bytes[1] === 0x4b && // K
    bytes[2] === 0x03 &&
    bytes[3] === 0x04
  );
}

function normalizeMime(raw: string | undefined | null): string {
  return (raw ?? '').toLowerCase().split(';')[0].trim();
}

export function createMediaRoutes() {
  const routes = new Hono<AppEnv>();

  routes.post('/media/upload', requireAuth, async (c) => {
    const auth = c.get('auth');
    const requestContentType = normalizeMime(c.req.header('Content-Type'));

    let purpose = 'product';
    let contentType = '';
    let bytes: Uint8Array;

    if (requestContentType === 'multipart/form-data') {
      let formData: FormData;
      try {
        formData = await c.req.formData();
      } catch {
        return c.json(
          {
            error: 'VALIDATION_ERROR',
            message: 'Body multipart/form-data tidak valid.',
          },
          400,
        );
      }

      const fileEntry = formData.get('file');
      if (!fileEntry || typeof fileEntry === 'string') {
        return c.json(
          {
            error: 'VALIDATION_ERROR',
            message: 'Field file wajib diisi pada upload gambar.',
          },
          400,
        );
      }

      const purposeEntry = formData.get('purpose');
      if (typeof purposeEntry === 'string' && purposeEntry.trim().length > 0) {
        purpose = purposeEntry.trim().toLowerCase();
      }
      contentType = normalizeMime(fileEntry.type);
      bytes = new Uint8Array(await fileEntry.arrayBuffer());
    } else {
      const queryPurpose = c.req.query('purpose');
      if (queryPurpose && queryPurpose.trim().length > 0) {
        purpose = queryPurpose.trim().toLowerCase();
      }
      contentType = requestContentType;
      bytes = new Uint8Array(await c.req.arrayBuffer());
    }

    if (!ALLOWED_PURPOSES.has(purpose)) {
      return c.json(
        {
          error: 'VALIDATION_ERROR',
          message: 'Purpose media harus product, logo, atau general.',
        },
        400,
      );
    }

    const ext = ALLOWED_MEDIA_TYPES[contentType];
    if (!ext) {
      return c.json(
        {
          error: 'UNSUPPORTED_MEDIA_TYPE',
          message: 'Format file harus JPEG, PNG, atau WebP.',
        },
        415,
      );
    }

    if (bytes.byteLength === 0) {
      return c.json(
        {
          error: 'VALIDATION_ERROR',
          message: 'File gambar tidak boleh kosong.',
        },
        400,
      );
    }

    const maxBytes = purpose === 'logo' ? MAX_LOGO_BYTES : MAX_MEDIA_BYTES;
    if (bytes.byteLength > maxBytes) {
      return c.json(
        {
          error: 'PAYLOAD_TOO_LARGE',
          message: `Ukuran file melebihi batas maksimal ${Math.floor(maxBytes / (1024 * 1024))} MB.`,
        },
        413,
      );
    }

    if (!hasValidMagicBytes(bytes, contentType)) {
      return c.json(
        {
          error: 'INVALID_MEDIA_CONTENT',
          message: 'Isi file tidak sesuai dengan format gambar yang dikirim.',
        },
        400,
      );
    }

    const key = `${purpose}_${crypto.randomUUID()}.${ext}`;
    const r2Key = `${auth.storeId}/${key}`;
    const buffer = bytes.buffer.slice(
      bytes.byteOffset,
      bytes.byteOffset + bytes.byteLength,
    ) as ArrayBuffer;
    const createdAt = Date.now();

    await c.env.MEDIA_BUCKET.put(r2Key, buffer, {
      httpMetadata: { contentType },
    });

    try {
      await c.env.DB.prepare(
        `INSERT INTO media_objects
          (key, store_id, content_type, size_bytes, uploaded_by_device_id, created_at)
         VALUES (?, ?, ?, ?, ?, ?)`,
      )
        .bind(key, auth.storeId, contentType, bytes.byteLength, auth.deviceId, createdAt)
        .run();
    } catch (error) {
      try {
        await c.env.MEDIA_BUCKET.delete(r2Key);
      } catch {
        // Best-effort cleanup if D1 insert fails.
      }
      throw error;
    }

    return c.json(
      {
        key,
        url: `/media/${key}`,
        contentType,
        sizeBytes: bytes.byteLength,
        createdAt,
      },
      201,
    );
  });

  routes.post('/exports', requireAuth, async (c) => {
    const auth = c.get('auth');
    const contentType = normalizeMime(c.req.header('Content-Type'));
    if (contentType !== XLSX_CONTENT_TYPE) {
      return c.json(
        {
          error: 'UNSUPPORTED_MEDIA_TYPE',
          message: 'Format arsip ekspor harus XLSX.',
        },
        415,
      );
    }

    const bytes = new Uint8Array(await c.req.arrayBuffer());
    if (bytes.byteLength === 0) {
      return c.json(
        {
          error: 'VALIDATION_ERROR',
          message: 'Berkas ekspor tidak boleh kosong.',
        },
        400,
      );
    }
    if (bytes.byteLength > MAX_EXPORT_BYTES) {
      return c.json(
        {
          error: 'PAYLOAD_TOO_LARGE',
          message: 'Ukuran berkas ekspor melebihi batas maksimal 10 MB.',
        },
        413,
      );
    }
    if (!hasValidXlsxHeader(bytes)) {
      return c.json(
        {
          error: 'INVALID_EXPORT_CONTENT',
          message: 'Isi berkas tidak sesuai dengan format XLSX.',
        },
        400,
      );
    }

    const key = `export_${crypto.randomUUID()}.xlsx`;
    const r2Key = `${auth.storeId}/${key}`;
    const buffer = bytes.buffer.slice(
      bytes.byteOffset,
      bytes.byteOffset + bytes.byteLength,
    ) as ArrayBuffer;
    const createdAt = Date.now();

    await c.env.MEDIA_BUCKET.put(r2Key, buffer, {
      httpMetadata: { contentType: XLSX_CONTENT_TYPE },
    });

    try {
      await c.env.DB.prepare(
        `INSERT INTO media_objects
          (key, store_id, content_type, size_bytes, uploaded_by_device_id, created_at)
         VALUES (?, ?, ?, ?, ?, ?)`,
      )
        .bind(
          key,
          auth.storeId,
          XLSX_CONTENT_TYPE,
          bytes.byteLength,
          auth.deviceId,
          createdAt,
        )
        .run();
    } catch (error) {
      try {
        await c.env.MEDIA_BUCKET.delete(r2Key);
      } catch {
        // Best-effort cleanup if D1 insert fails.
      }
      throw error;
    }

    return c.json(
      {
        key,
        url: `/media/${key}`,
        contentType: XLSX_CONTENT_TYPE,
        sizeBytes: bytes.byteLength,
        createdAt,
      },
      201,
    );
  });

  routes.get('/media/:key', requireAuth, async (c) => {
    const auth = c.get('auth');
    const key = c.req.param('key');
    if (!MEDIA_KEY_PATTERN.test(key)) {
      return c.json(
        {
          error: 'INVALID_MEDIA_KEY',
          message: 'Kunci media tidak valid.',
        },
        400,
      );
    }

    const row = await c.env.DB.prepare(
      `SELECT key, store_id, content_type, size_bytes
         FROM media_objects
        WHERE key = ? AND store_id = ?`,
    )
      .bind(key, auth.storeId)
      .first<MediaObjectRow>();

    if (!row) {
      return c.json(
        {
          error: 'MEDIA_NOT_FOUND',
          message: 'Media tidak ditemukan.',
        },
        404,
      );
    }

    const object = await c.env.MEDIA_BUCKET.get(`${auth.storeId}/${row.key}`);
    if (!object) {
      return c.json(
        {
          error: 'MEDIA_NOT_FOUND',
          message: 'Media tidak ditemukan di penyimpanan.',
        },
        404,
      );
    }

    const arrayBuffer = await object.arrayBuffer();
    const headers: Record<string, string> = {
      'Content-Type': row.content_type,
      'Content-Length': String(row.size_bytes),
      'Cache-Control': 'private, max-age=86400',
    };
    if (object.httpEtag) {
      headers.ETag = object.httpEtag;
    }

    return new Response(arrayBuffer, { status: 200, headers });
  });

  routes.delete('/media/:key', requireAuth, async (c) => {
    const auth = c.get('auth');
    const key = c.req.param('key');
    if (!MEDIA_KEY_PATTERN.test(key)) {
      return c.json(
        {
          error: 'INVALID_MEDIA_KEY',
          message: 'Kunci media tidak valid.',
        },
        400,
      );
    }

    const row = await c.env.DB.prepare(
      `SELECT key, store_id, content_type, size_bytes
         FROM media_objects
        WHERE key = ? AND store_id = ?`,
    )
      .bind(key, auth.storeId)
      .first<MediaObjectRow>();

    if (!row) {
      return c.json(
        {
          error: 'MEDIA_NOT_FOUND',
          message: 'Media tidak ditemukan.',
        },
        404,
      );
    }

    await c.env.MEDIA_BUCKET.delete(`${auth.storeId}/${row.key}`);
    await c.env.DB.prepare(
      'DELETE FROM media_objects WHERE key = ? AND store_id = ?',
    )
      .bind(row.key, auth.storeId)
      .run();

    return c.json({ deleted: true, key: row.key });
  });

  return routes;
}
