#!/usr/bin/env node
import { execFileSync } from 'node:child_process';
import { createHash, randomUUID } from 'node:crypto';
import { existsSync, readFileSync, unlinkSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join, resolve } from 'node:path';
import { stdin, stdout } from 'node:process';
import { createInterface } from 'node:readline/promises';
import { fileURLToPath, pathToFileURL } from 'node:url';

function resolveDefaultApiUrl() {
  const fromEnv =
    process.env.ECO_API_BASE_URL?.trim() || process.env.API_BASE_URL?.trim();
  if (fromEnv) return fromEnv.replace(/\/+$/, '');
  try {
    const rootEnvPath = resolve(
      fileURLToPath(new URL('..', import.meta.url)),
      '..',
      '.env',
    );
    if (existsSync(rootEnvPath)) {
      const content = readFileSync(rootEnvPath, 'utf8');
      const map = new Map();
      for (const line of content.split(/\r?\n/)) {
        const trimmed = line.trim();
        if (!trimmed || trimmed.startsWith('#')) continue;
        const eq = trimmed.indexOf('=');
        if (eq === -1) continue;
        const key = trimmed.slice(0, eq).trim();
        const val = trimmed.slice(eq + 1).trim();
        if (val) map.set(key, val);
      }
      const fromFile = map.get('ECO_API_BASE_URL') || map.get('API_BASE_URL');
      if (fromFile) return fromFile.replace(/\/+$/, '');
    }
  } catch {
    // Fallback to localhost.
  }
  return 'http://localhost:8787';
}

const DEFAULT_API_URL = resolveDefaultApiUrl();
const DEFAULT_CSV_PATH =
  'C:\\Users\\ASUS\\Documents\\GitHub\\ecopos-database\\hasil.csv';
const DEFAULT_DB_NAME = 'ecopos-db';
const DEFAULT_CHUNK_SIZE = 25;
const MAX_CHUNK_SIZE = 500;
const DEFAULT_DELAY_MS = 250;
const MAX_DELAY_MS = 10_000;
const DEFAULT_SQL_BATCH_SIZE = 400;
const MAX_SQL_BATCH_SIZE = 1000;
const MAX_RETRIES = 6;
const MAX_D1_RETRIES = 3;
const EMAIL_PATTERN = /^[^\s@]+@[^\s@]+\.[^\s@]+$/;

const CATEGORY_COLORS = [
  0xfff44336, // red
  0xff9c27b0, // purple
  0xffffc107, // amber
  0xffe91e63, // pink
  0xff2e7d32, // green
  0xff03a9f4, // light blue
  0xff5e35b1, // deep purple
  0xff795548, // brown
  0xff009688, // teal
  0xffff7043, // deep orange
];

/**
 * Generates a deterministic RFC-4122-shaped UUID from a store-scoped key so
 * re-running the importer updates existing records instead of duplicating them.
 */
export function deterministicUuid(namespaceKey) {
  const hex = createHash('sha256').update(namespaceKey).digest('hex');
  return [
    hex.slice(0, 8),
    hex.slice(8, 12),
    `5${hex.slice(13, 16)}`,
    `${((Number.parseInt(hex.slice(16, 18), 16) & 0x3f) | 0x80)
      .toString(16)
      .padStart(2, '0')}${hex.slice(18, 20)}`,
    hex.slice(20, 32),
  ].join('-');
}

/**
 * RFC 4180 CSV parser supporting UTF-8 BOM, CRLF/LF, quoted fields with commas,
 * and escaped double quotes (`""`).
 */
export function parseCsvText(rawText) {
  const text = rawText.startsWith('\uFEFF') ? rawText.slice(1) : rawText;
  const rows = [];
  let row = [];
  let field = '';
  let inQuotes = false;

  for (let i = 0; i < text.length; i += 1) {
    const ch = text[i];
    if (inQuotes) {
      if (ch === '"') {
        if (text[i + 1] === '"') {
          field += '"';
          i += 1;
        } else {
          inQuotes = false;
        }
      } else {
        field += ch;
      }
      continue;
    }

    if (ch === '"') {
      inQuotes = true;
    } else if (ch === ',') {
      row.push(field);
      field = '';
    } else if (ch === '\r') {
      if (text[i + 1] === '\n') i += 1;
      row.push(field);
      rows.push(row);
      row = [];
      field = '';
    } else if (ch === '\n') {
      row.push(field);
      rows.push(row);
      row = [];
      field = '';
    } else {
      field += ch;
    }
  }

  if (field.length > 0 || row.length > 0) {
    row.push(field);
    rows.push(row);
  }
  return rows;
}

export function parseMoney(raw) {
  const trimmed = String(raw ?? '').trim();
  if (trimmed === '') return 0;
  let cleaned = trimmed
    .replace(/\s+/g, '')
    .replace(/^(rp\.?|idr)/i, '')
    .replace(/_/g, '');
  if (!/^-?[0-9.,]+$/.test(cleaned)) return null;
  const hasComma = cleaned.includes(',');
  const hasDot = cleaned.includes('.');
  if (hasComma && hasDot) {
    if (cleaned.lastIndexOf(',') > cleaned.lastIndexOf('.')) {
      cleaned = cleaned.replace(/\./g, '').replace(',', '.');
    } else {
      cleaned = cleaned.replace(/,/g, '');
    }
  } else if (hasComma) {
    cleaned = cleaned.replace(/,/g, '');
  }
  const value = Number(cleaned);
  if (!Number.isFinite(value) || value < 0) return null;
  return Math.round(value);
}

export function parseNumber(raw) {
  const trimmed = String(raw ?? '').trim();
  if (trimmed === '') return 0;
  let cleaned = trimmed.replace(/\s+/g, '');
  if (!/^-?[0-9.,]+$/.test(cleaned)) return null;
  const hasComma = cleaned.includes(',');
  const hasDot = cleaned.includes('.');
  if (hasComma && hasDot) {
    if (cleaned.lastIndexOf(',') > cleaned.lastIndexOf('.')) {
      cleaned = cleaned.replace(/\./g, '').replace(',', '.');
    } else {
      cleaned = cleaned.replace(/,/g, '');
    }
  } else if (hasComma) {
    cleaned = cleaned.replace(/,/g, '.');
  }
  const value = Number(cleaned);
  if (!Number.isFinite(value)) return null;
  return value;
}

export function parseYesNo(raw) {
  const value = String(raw ?? '').trim().toLowerCase();
  if (value === '') return false;
  if (['yes', 'y', 'true', '1', 'ya'].includes(value)) return true;
  if (['no', 'n', 'false', '0', 'tidak'].includes(value)) return false;
  return null;
}

/**
 * Parses CSV text and builds parent-before-child `/sync/push` operations for
 * categories, units, and products.
 */
export function buildImportPlan(csvText, options = {}) {
  const storeId = options.storeId ?? 'dry-run-store';
  const deviceId = options.deviceId ?? 'cli-importer';
  const duplicatesMode = options.duplicates === 'keep-all' ? 'keep-all' : 'dedup';
  const now = options.now ?? Date.now();

  const rows = parseCsvText(csvText);
  const headerIdx = rows.findIndex((r) =>
    r.some((cell) => String(cell ?? '').trim().length > 0),
  );
  if (headerIdx === -1) {
    throw new Error('Berkas CSV kosong atau tidak memiliki header.');
  }

  const headerRow = rows[headerIdx].map((h) => String(h ?? '').trim().toLowerCase());
  const colIndex = new Map();
  for (let i = 0; i < headerRow.length; i += 1) {
    if (headerRow[i]) colIndex.set(headerRow[i], i);
  }
  if (!colIndex.has('name')) {
    throw new Error('Kolom "name" tidak ditemukan pada header CSV.');
  }

  const cell = (row, key) => {
    const idx = colIndex.get(key);
    return idx === undefined ? '' : String(row[idx] ?? '').trim();
  };

  const categories = new Map(); // lowerName -> op
  const units = new Map(); // lowerName -> op
  const products = new Map(); // productId -> op
  const nameCounts = new Map(); // lowerName -> occurrence count (keep-all)
  const skipped = [];
  let duplicateMergedCount = 0;

  // Always ensure default 'pcs' unit exists.
  const ensureUnit = (rawUnit) => {
    const unitName = rawUnit.trim() || 'pcs';
    const lower = unitName.toLowerCase();
    if (!units.has(lower)) {
      const id = deterministicUuid(`${storeId}:unit:${lower}`);
      units.set(lower, {
        opId: randomUUID(),
        entityType: 'units',
        entityId: id,
        operation: 'UPSERT',
        payload: {
          id,
          name: unitName,
          is_fraction: false,
          updated_at: now,
          deleted_at: null,
          device_id: deviceId,
        },
      });
    }
    return unitName;
  };
  ensureUnit('pcs');

  const ensureCategory = (rawCategory) => {
    const catName = rawCategory.trim();
    if (!catName || catName.toLowerCase() === 'tanpa kategori') {
      return null;
    }
    const lower = catName.toLowerCase();
    if (!categories.has(lower)) {
      const id = deterministicUuid(`${storeId}:cat:${lower}`);
      const colorValue = CATEGORY_COLORS[categories.size % CATEGORY_COLORS.length];
      categories.set(lower, {
        opId: randomUUID(),
        entityType: 'categories',
        entityId: id,
        operation: 'UPSERT',
        payload: {
          id,
          name: catName,
          color_value: colorValue,
          sort_order: categories.size,
          updated_at: now,
          deleted_at: null,
          device_id: deviceId,
        },
      });
    }
    return categories.get(lower).entityId;
  };

  for (let i = headerIdx + 1; i < rows.length; i += 1) {
    const rawRow = rows[i];
    if (rawRow.every((c) => String(c ?? '').trim() === '')) continue;
    const rowNumber = i + 1;

    if (rawRow.some((c) => String(c ?? '').trimStart().startsWith('='))) {
      skipped.push({ row: rowNumber, reason: 'Mengandung formula (=)' });
      continue;
    }

    const name = cell(rawRow, 'name');
    if (!name) {
      skipped.push({ row: rowNumber, reason: 'Nama produk kosong' });
      continue;
    }

    const sku = cell(rawRow, 'sku');
    const barcode = cell(rawRow, 'barcode');
    const salesPrice = parseMoney(cell(rawRow, 'sales_price'));
    const productCost = parseMoney(cell(rawRow, 'product_cost'));
    const stock = parseNumber(cell(rawRow, 'stock'));
    const warningLimit = parseMoney(cell(rawRow, 'warning_limit'));
    const featured = parseYesNo(cell(rawRow, 'featured'));
    const unlimited = parseYesNo(cell(rawRow, 'unlimited'));

    if (
      salesPrice === null ||
      productCost === null ||
      stock === null ||
      warningLimit === null ||
      featured === null ||
      unlimited === null
    ) {
      skipped.push({
        row: rowNumber,
        name,
        reason: 'Nilai angka atau yes/no tidak valid',
      });
      continue;
    }

    const categoryId = ensureCategory(cell(rawRow, 'category'));
    const unit = ensureUnit(cell(rawRow, 'unit'));
    const image = cell(rawRow, 'image') || null;

    let key;
    if (sku) {
      key = `${storeId}:prod:sku:${sku.toLowerCase()}`;
    } else {
      const lowerName = name.toLowerCase();
      if (duplicatesMode === 'keep-all') {
        const count = (nameCounts.get(lowerName) ?? 0) + 1;
        nameCounts.set(lowerName, count);
        key = `${storeId}:prod:name:${lowerName}#${count}`;
      } else {
        key = `${storeId}:prod:name:${lowerName}`;
      }
    }

    const id = deterministicUuid(key);
    if (products.has(id)) {
      duplicateMergedCount += 1;
    }

    products.set(id, {
      opId: randomUUID(),
      entityType: 'products',
      entityId: id,
      operation: 'UPSERT',
      payload: {
        id,
        name,
        sku: sku || null,
        barcode: barcode || null,
        category_id: categoryId,
        sales_price: salesPrice,
        product_cost: productCost,
        stock,
        warning_limit: warningLimit,
        unit,
        is_featured: featured,
        unlimited,
        has_variants: false,
        wholesale_enabled: false,
        image_key: image,
        updated_at: now,
        deleted_at: null,
        device_id: deviceId,
      },
    });
  }

  const categoryOps = [...categories.values()];
  const unitOps = [...units.values()];
  const productOps = [...products.values()];

  return {
    ops: [...categoryOps, ...unitOps, ...productOps],
    stats: {
      totalDataRows: rows.length - headerIdx - 1,
      categories: categoryOps.length,
      units: unitOps.length,
      products: productOps.length,
      duplicateMerged: duplicateMergedCount,
      skipped: skipped.length,
      duplicatesMode,
    },
    skipped,
  };
}

export function sqlLiteral(value) {
  if (value === null || value === undefined) return 'NULL';
  if (typeof value === 'boolean') return value ? '1' : '0';
  if (typeof value === 'number') {
    if (!Number.isFinite(value)) {
      throw new Error(`Nilai angka SQL tidak valid: ${value}`);
    }
    return String(value);
  }
  const clean = String(value).replaceAll('\0', '').replaceAll("'", "''");
  return `'${clean}'`;
}

/**
 * Generates semicolon-terminated SQLite UPSERT statements compatible with
 * Cloudflare D1 `--remote --file` (no explicit BEGIN/COMMIT transactions).
 * Existing product `stock` is preserved on conflict to match `sync.ts`.
 */
export function buildDirectD1SqlStatements(ops, options = {}) {
  const storeId = options.storeId;
  if (!storeId) {
    throw new Error('storeId wajib diisi untuk membuat SQL direct-d1.');
  }
  const serverTime = Math.trunc(options.serverTime ?? Date.now());
  const statements = [];

  for (const op of ops) {
    const p = op.payload ?? {};
    const updatedAt = Math.trunc(p.updated_at ?? serverTime);
    const deletedAt =
      p.deleted_at === null || p.deleted_at === undefined
        ? null
        : Math.trunc(p.deleted_at);
    const deviceId = p.device_id ?? 'cli-direct-d1';

    if (op.entityType === 'categories') {
      statements.push(
        `INSERT INTO categories (id, store_id, name, color_value, sort_order, updated_at, server_updated_at, deleted_at, device_id) ` +
          `VALUES (${sqlLiteral(p.id)}, ${sqlLiteral(storeId)}, ${sqlLiteral(p.name)}, ${sqlLiteral(Math.trunc(p.color_value ?? 0))}, ${sqlLiteral(Math.trunc(p.sort_order ?? 0))}, ${sqlLiteral(updatedAt)}, ${sqlLiteral(serverTime)}, ${sqlLiteral(deletedAt)}, ${sqlLiteral(deviceId)}) ` +
          `ON CONFLICT(id) DO UPDATE SET ` +
          `name = excluded.name, color_value = excluded.color_value, sort_order = excluded.sort_order, ` +
          `updated_at = excluded.updated_at, server_updated_at = excluded.server_updated_at, deleted_at = excluded.deleted_at, device_id = excluded.device_id ` +
          `WHERE categories.store_id = excluded.store_id;`,
      );
      continue;
    }

    if (op.entityType === 'units') {
      statements.push(
        `INSERT INTO units (id, store_id, name, is_fraction, updated_at, server_updated_at, deleted_at, device_id) ` +
          `VALUES (${sqlLiteral(p.id)}, ${sqlLiteral(storeId)}, ${sqlLiteral(p.name)}, ${sqlLiteral(Boolean(p.is_fraction))}, ${sqlLiteral(updatedAt)}, ${sqlLiteral(serverTime)}, ${sqlLiteral(deletedAt)}, ${sqlLiteral(deviceId)}) ` +
          `ON CONFLICT(id) DO UPDATE SET ` +
          `name = excluded.name, is_fraction = excluded.is_fraction, ` +
          `updated_at = excluded.updated_at, server_updated_at = excluded.server_updated_at, deleted_at = excluded.deleted_at, device_id = excluded.device_id ` +
          `WHERE units.store_id = excluded.store_id;`,
      );
      continue;
    }

    if (op.entityType === 'products') {
      statements.push(
        `INSERT INTO products (id, store_id, name, sku, barcode, category_id, sales_price, product_cost, stock, warning_limit, unit, is_featured, unlimited, has_variants, wholesale_enabled, image_key, updated_at, server_updated_at, deleted_at, device_id) ` +
          `VALUES (${sqlLiteral(p.id)}, ${sqlLiteral(storeId)}, ${sqlLiteral(p.name)}, ${sqlLiteral(p.sku ?? null)}, ${sqlLiteral(p.barcode ?? null)}, ${sqlLiteral(p.category_id ?? null)}, ${sqlLiteral(p.sales_price ?? 0)}, ${sqlLiteral(p.product_cost ?? 0)}, ${sqlLiteral(p.stock ?? 0)}, ${sqlLiteral(p.warning_limit ?? 0)}, ${sqlLiteral(p.unit ?? 'pcs')}, ${sqlLiteral(Boolean(p.is_featured))}, ${sqlLiteral(Boolean(p.unlimited))}, ${sqlLiteral(Boolean(p.has_variants))}, ${sqlLiteral(Boolean(p.wholesale_enabled))}, ${sqlLiteral(p.image_key ?? null)}, ${sqlLiteral(updatedAt)}, ${sqlLiteral(serverTime)}, ${sqlLiteral(deletedAt)}, ${sqlLiteral(deviceId)}) ` +
          `ON CONFLICT(id) DO UPDATE SET ` +
          `name = excluded.name, sku = excluded.sku, barcode = excluded.barcode, category_id = excluded.category_id, ` +
          `sales_price = excluded.sales_price, product_cost = excluded.product_cost, warning_limit = excluded.warning_limit, ` +
          `unit = excluded.unit, is_featured = excluded.is_featured, unlimited = excluded.unlimited, ` +
          `has_variants = excluded.has_variants, wholesale_enabled = excluded.wholesale_enabled, image_key = excluded.image_key, ` +
          `updated_at = excluded.updated_at, server_updated_at = excluded.server_updated_at, deleted_at = excluded.deleted_at, device_id = excluded.device_id ` +
          `WHERE products.store_id = excluded.store_id;`,
      );
      continue;
    }

    throw new Error(`Tipe entitas tidak didukung untuk direct-d1: ${op.entityType}`);
  }

  return statements;
}

function parseWranglerD1Json(stdoutText) {
  const text = String(stdoutText ?? '');
  const start = text.indexOf('[');
  const end = text.lastIndexOf(']');
  if (start === -1 || end === -1 || end < start) {
    throw new Error(
      `Output Wrangler D1 tidak mengandung JSON yang valid: ${text.replace(/\s+/g, ' ').trim().slice(0, 160)}`,
    );
  }
  const parsed = JSON.parse(text.slice(start, end + 1));
  if (!Array.isArray(parsed)) {
    throw new Error('Output JSON Wrangler D1 bukan berupa array.');
  }
  return parsed;
}

function executeWranglerSqlCommand(
  sql,
  { db = DEFAULT_DB_NAME, local = false } = {},
) {
  const backendDir = fileURLToPath(new URL('..', import.meta.url));
  const wranglerBin = resolve(
    backendDir,
    'node_modules/wrangler/bin/wrangler.js',
  );
  try {
    const output = execFileSync(
      process.execPath,
      [
        wranglerBin,
        'd1',
        'execute',
        db,
        local ? '--local' : '--remote',
        '--yes',
        '--json',
        '--command',
        sql,
      ],
      {
        cwd: backendDir,
        encoding: 'utf8',
        stdio: ['ignore', 'pipe', 'pipe'],
        env: { ...process.env, WRANGLER_HIDE_BANNER: 'true' },
      },
    );
    return parseWranglerD1Json(output);
  } catch (error) {
    const stderr =
      error && typeof error === 'object' && 'stderr' in error
        ? String(error.stderr ?? '').trim()
        : '';
    const message = error instanceof Error ? error.message : String(error);
    throw new Error(
      `Gagal menjalankan Wrangler D1: ${stderr || message}`,
    );
  }
}

async function executeWranglerSqlFile(
  sql,
  { db = DEFAULT_DB_NAME, local = false } = {},
) {
  const backendDir = fileURLToPath(new URL('..', import.meta.url));
  const wranglerBin = resolve(
    backendDir,
    'node_modules/wrangler/bin/wrangler.js',
  );
  const tmpPath = join(tmpdir(), `ecopos-import-${randomUUID()}.sql`);

  writeFileSync(tmpPath, sql, { encoding: 'utf8', mode: 0o600 });
  try {
    let lastError;
    for (let attempt = 1; attempt <= MAX_D1_RETRIES; attempt += 1) {
      try {
        const output = execFileSync(
          process.execPath,
          [
            wranglerBin,
            'd1',
            'execute',
            db,
            local ? '--local' : '--remote',
            '--yes',
            '--json',
            '--file',
            tmpPath,
          ],
          {
            cwd: backendDir,
            encoding: 'utf8',
            stdio: ['ignore', 'pipe', 'pipe'],
            env: { ...process.env, WRANGLER_HIDE_BANNER: 'true' },
          },
        );
        return parseWranglerD1Json(output);
      } catch (error) {
        const stderr =
          error && typeof error === 'object' && 'stderr' in error
            ? String(error.stderr ?? '').trim()
            : '';
        const message = error instanceof Error ? error.message : String(error);
        lastError = new Error(
          `Gagal menjalankan Wrangler D1: ${stderr || message}`,
        );
        if (attempt < MAX_D1_RETRIES) {
          await new Promise((r) => setTimeout(r, 2000 * attempt));
        }
      }
    }
    throw lastError ?? new Error('Gagal mengeksekusi SQL ke D1.');
  } finally {
    try {
      unlinkSync(tmpPath);
    } catch {
      // Abaikan kegagalan hapus berkas sementara.
    }
  }
}

function parseArgs(argv) {
  const opts = {
    file: existsSync(DEFAULT_CSV_PATH) ? DEFAULT_CSV_PATH : '',
    api: DEFAULT_API_URL,
    chunkSize: DEFAULT_CHUNK_SIZE,
    delayMs: DEFAULT_DELAY_MS,
    startBatch: 1,
    duplicates: 'dedup',
    directD1: false,
    email: '',
    db: DEFAULT_DB_NAME,
    local: false,
    sqlBatchSize: DEFAULT_SQL_BATCH_SIZE,
    dryRun: false,
    help: false,
  };

  for (let i = 0; i < argv.length; i += 1) {
    const arg = argv[i];
    if (arg === '--dry-run') {
      opts.dryRun = true;
    } else if (arg === '--direct-d1') {
      opts.directD1 = true;
    } else if (arg === '--local') {
      opts.local = true;
    } else if (arg === '--remote') {
      opts.local = false;
    } else if (arg === '--help' || arg === '-h') {
      opts.help = true;
    } else if (arg === '--file' && argv[i + 1]) {
      opts.file = argv[++i];
    } else if (arg === '--api' && argv[i + 1]) {
      opts.api = argv[++i].replace(/\/+$/, '');
    } else if (arg === '--email' && argv[i + 1]) {
      opts.email = argv[++i].trim();
    } else if (arg === '--db' && argv[i + 1]) {
      opts.db = argv[++i].trim();
    } else if (arg === '--chunk-size' && argv[i + 1]) {
      const parsed = Number.parseInt(argv[++i], 10);
      if (!Number.isFinite(parsed) || parsed < 1 || parsed > MAX_CHUNK_SIZE) {
        throw new Error(`--chunk-size harus antara 1 dan ${MAX_CHUNK_SIZE}.`);
      }
      opts.chunkSize = parsed;
    } else if (arg === '--delay-ms' && argv[i + 1]) {
      const parsed = Number.parseInt(argv[++i], 10);
      if (!Number.isFinite(parsed) || parsed < 0 || parsed > MAX_DELAY_MS) {
        throw new Error(`--delay-ms harus antara 0 dan ${MAX_DELAY_MS}.`);
      }
      opts.delayMs = parsed;
    } else if (arg === '--start-batch' && argv[i + 1]) {
      const parsed = Number.parseInt(argv[++i], 10);
      if (!Number.isFinite(parsed) || parsed < 1) {
        throw new Error('--start-batch harus integer >= 1.');
      }
      opts.startBatch = parsed;
    } else if (arg === '--sql-batch-size' && argv[i + 1]) {
      const parsed = Number.parseInt(argv[++i], 10);
      if (!Number.isFinite(parsed) || parsed < 1 || parsed > MAX_SQL_BATCH_SIZE) {
        throw new Error(`--sql-batch-size harus antara 1 dan ${MAX_SQL_BATCH_SIZE}.`);
      }
      opts.sqlBatchSize = parsed;
    } else if (arg === '--duplicates' && argv[i + 1]) {
      const mode = argv[++i];
      if (mode !== 'dedup' && mode !== 'keep-all') {
        throw new Error('--duplicates harus "dedup" atau "keep-all".');
      }
      opts.duplicates = mode;
    } else if (!arg.startsWith('-') && !opts.file) {
      opts.file = arg;
    } else {
      throw new Error(`Argumen tidak dikenal: ${arg}`);
    }
  }
  return opts;
}

function printHelp() {
  console.log(`
ECO POS — Impor Massal CSV ke Cloudflare D1

Penggunaan:
  node scripts/import-csv.mjs [opsi]

Opsi Umum:
  --file <path>              Path berkas CSV (default: hasil.csv bila ada)
  --duplicates <dedup|keep-all>
                             Penanganan nama duplikat tanpa SKU (default: dedup)
  --start-batch <N>          Mulai dari batch ke-N (1-indexed, default: 1)
  --dry-run                  Uji parsing CSV tanpa koneksi / login
  -h, --help                 Tampilkan bantuan ini

Opsi Mode HTTP API (default):
  --api <url>                URL Worker API (default: ${DEFAULT_API_URL})
  --chunk-size <1..500>      Jumlah operasi per batch push (default: ${DEFAULT_CHUNK_SIZE})
  --delay-ms <0..10000>      Jeda antar batch dalam ms (default: ${DEFAULT_DELAY_MS})

Opsi Mode Langsung D1 (disarankan untuk katalog 5.000+ produk):
  --direct-d1                Tulis langsung ke D1 via Wrangler SQL (hindari 503 Worker)
  --email <email>            Email akun toko tujuan yang sudah terdaftar
  --db <name>                Nama database D1 (default: ${DEFAULT_DB_NAME})
  --local                    Jalankan ke D1 lokal (default: --remote)
  --sql-batch-size <1..1000> Jumlah statement SQL per berkas (default: ${DEFAULT_SQL_BATCH_SIZE})
`);
}

async function promptSecret(label) {
  if (!stdin.isTTY) {
    const rl = createInterface({ input: stdin, output: stdout });
    try {
      return await rl.question(label);
    } finally {
      rl.close();
    }
  }

  return new Promise((resolve, reject) => {
    let value = '';
    stdout.write(label);
    const wasRaw = stdin.isRaw;
    stdin.setRawMode(true);
    stdin.resume();
    stdin.setEncoding('utf8');

    const cleanup = () => {
      stdin.off('data', onData);
      stdin.setRawMode(Boolean(wasRaw));
      stdin.pause();
    };

    const onData = (chunk) => {
      for (const ch of String(chunk)) {
        if (ch === '\r' || ch === '\n') {
          cleanup();
          stdout.write('\n');
          resolve(value);
          return;
        }
        if (ch === '\u0003') {
          cleanup();
          stdout.write('\n');
          reject(new Error('Dibatalkan oleh pengguna.'));
          return;
        }
        if (ch === '\u0008' || ch === '\u007f') {
          if (value.length > 0) {
            value = value.slice(0, -1);
            stdout.write('\b \b');
          }
          continue;
        }
        value += ch;
        stdout.write('*');
      }
    };

    stdin.on('data', onData);
  });
}

async function promptText(rl, label) {
  return (await rl.question(label)).trim();
}

async function jsonRequest(url, options = {}) {
  const res = await fetch(url, {
    ...options,
    headers: {
      Accept: 'application/json',
      ...(options.body ? { 'Content-Type': 'application/json' } : {}),
      ...(options.headers ?? {}),
    },
  });
  let data = {};
  let rawSnippet = '';
  const text = await res.text();
  if (text) {
    try {
      data = JSON.parse(text);
    } catch {
      data = {};
      rawSnippet = text.replace(/\s+/g, ' ').trim().slice(0, 160);
    }
  }
  const retryAfterHeader = res.headers.get('retry-after');
  const retryAfterSec =
    retryAfterHeader && /^\d+(\.\d+)?$/.test(retryAfterHeader.trim())
      ? Number(retryAfterHeader.trim())
      : 0;
  const retryAfterMs = retryAfterSec > 0 ? Math.ceil(retryAfterSec * 1000) : 0;
  return { status: res.status, ok: res.ok, data, rawSnippet, retryAfterMs };
}

async function pushChunkWithRetry(api, token, ops) {
  let lastError;
  for (let attempt = 1; attempt <= MAX_RETRIES; attempt += 1) {
    let waitMs = 2000 * attempt;
    try {
      const res = await jsonRequest(`${api}/sync/push`, {
        method: 'POST',
        headers: { Authorization: `Bearer ${token}` },
        body: JSON.stringify({ ops }),
      });
      if (res.ok) return res.data;
      if (res.status >= 400 && res.status < 500) {
        throw new Error(
          `Server menolak batch (${res.status}): ${res.data.message ?? res.data.error ?? (res.rawSnippet || 'Error')}`,
        );
      }
      waitMs = Math.min(20_000, Math.max(res.retryAfterMs, 2000 * attempt));
      const detail = res.data.message ?? (res.rawSnippet || 'Coba lagi');
      lastError = new Error(`Server error (${res.status}): ${detail}`);
    } catch (error) {
      if (error instanceof Error && error.message.startsWith('Server menolak')) {
        throw error;
      }
      lastError = error;
    }
    if (attempt < MAX_RETRIES) {
      await new Promise((r) => setTimeout(r, waitMs));
    }
  }
  throw lastError ?? new Error('Gagal mengirim batch ke server.');
}

async function main() {
  const opts = parseArgs(process.argv.slice(2));
  if (opts.help) {
    printHelp();
    return;
  }
  if (!opts.file || !existsSync(opts.file)) {
    throw new Error(
      `Berkas CSV tidak ditemukan: "${opts.file}". Gunakan --file <path>.`,
    );
  }

  console.log(`Membaca CSV: ${opts.file}`);
  const csvText = readFileSync(opts.file, 'utf8');
  const preview = buildImportPlan(csvText, { duplicates: opts.duplicates });
  console.log(
    `Ringkasan parsing (${preview.stats.duplicatesMode}): ` +
      `${preview.stats.categories} kategori, ${preview.stats.units} satuan, ` +
      `${preview.stats.products} produk ` +
      `(digabung: ${preview.stats.duplicateMerged}, dilewati: ${preview.stats.skipped})`,
  );
  if (preview.skipped.length > 0) {
    console.log('Baris dilewati (maks 10):');
    for (const item of preview.skipped.slice(0, 10)) {
      console.log(`  - Baris ${item.row}: ${item.reason}`);
    }
  }

  if (opts.dryRun) {
    console.log('Mode --dry-run selesai. Tidak ada data yang dikirim.');
    return;
  }

  if (opts.directD1) {
    let email = opts.email;
    if (!email) {
      const rl = createInterface({ input: stdin, output: stdout });
      try {
        email = await promptText(rl, 'Email Akun Toko: ');
      } finally {
        rl.close();
      }
    }
    const normalizedEmail = email.trim().toLowerCase();
    if (!EMAIL_PATTERN.test(normalizedEmail)) {
      throw new Error(`Format email tidak valid: "${email}".`);
    }

    const targetLabel = opts.local ? `lokal (${opts.db})` : `remote (${opts.db})`;
    console.log(`Mencari akun toko di D1 ${targetLabel}...`);
    const lookupRes = executeWranglerSqlCommand(
      `SELECT id, name, email FROM stores WHERE lower(email) = ${sqlLiteral(normalizedEmail)} LIMIT 1;`,
      { db: opts.db, local: opts.local },
    );
    const store = lookupRes[0]?.results?.[0];
    if (!store || !store.id) {
      throw new Error(
        `Akun toko "${normalizedEmail}" belum ditemukan di D1. ` +
          'Daftarkan toko terlebih dahulu melalui aplikasi ECO POS atau mode HTTP tanpa --direct-d1.',
      );
    }

    console.log(`\nTerhubung ke toko "${store.name}" (${store.email}) via direct-d1.`);
    const now = Date.now();
    const plan = buildImportPlan(csvText, {
      storeId: store.id,
      deviceId: 'cli-direct-d1',
      duplicates: opts.duplicates,
      now,
    });
    const statements = buildDirectD1SqlStatements(plan.ops, {
      storeId: store.id,
      serverTime: now,
    });

    const batches = [];
    for (let i = 0; i < statements.length; i += opts.sqlBatchSize) {
      batches.push(statements.slice(i, i + opts.sqlBatchSize));
    }
    if (opts.startBatch > batches.length) {
      throw new Error(
        `--start-batch (${opts.startBatch}) melebihi jumlah batch (${batches.length}).`,
      );
    }

    const startedAt = Date.now();
    let totalStatements = 0;
    for (let i = opts.startBatch - 1; i < batches.length; i += 1) {
      stdout.write(
        `\rMenerapkan SQL batch ${i + 1}/${batches.length} (${totalStatements}/${statements.length} baris)...`,
      );
      await executeWranglerSqlFile(batches[i].join('\n'), {
        db: opts.db,
        local: opts.local,
      });
      totalStatements += batches[i].length;
    }
    stdout.write(
      `\rMenerapkan SQL batch ${batches.length}/${batches.length} (${totalStatements}/${statements.length} baris)...\n`,
    );

    const elapsedSec = ((Date.now() - startedAt) / 1000).toFixed(1);
    console.log(
      `\nSelesai dalam ${elapsedSec} detik! Total statement diterapkan: ${totalStatements} ` +
        `(${plan.stats.categories} kategori, ${plan.stats.units} satuan, ${plan.stats.products} produk).`,
    );
    console.log(
      'Sekarang buka aplikasi ECO POS -> Menu -> Akun & Perangkat -> Masuk dengan email & kata sandi yang sama, lalu lakukan tarik/sinkronisasi data.',
    );
    return;
  }

  console.log(`Memeriksa server: ${opts.api}/health`);
  const health = await jsonRequest(`${opts.api}/health`);
  if (!health.ok || health.data?.bindings?.d1 !== 'ok') {
    throw new Error(
      `Server/D1 tidak siap (status ${health.status}). Pastikan Worker aktif.`,
    );
  }

  const rl = createInterface({ input: stdin, output: stdout });
  let choice;
  let storeName = '';
  let email = '';
  try {
    console.log('\nPilih akun toko tujuan:');
    console.log('  1) Daftar akun toko baru');
    console.log('  2) Masuk ke akun toko yang sudah ada');
    choice = await promptText(rl, 'Pilihan (1/2): ');
    if (choice !== '1' && choice !== '2') {
      throw new Error('Pilihan harus 1 atau 2.');
    }
    if (choice === '1') {
      storeName = await promptText(rl, 'Nama Toko: ');
    }
    email = await promptText(rl, 'Email Akun Toko: ');
  } finally {
    rl.close();
  }

  const password = await promptSecret('Kata Sandi: ');
  const authPath = choice === '1' ? '/auth/register' : '/auth/login';
  const authBody =
    choice === '1'
      ? {
          storeName,
          email,
          password,
          deviceName: 'CLI Importer',
          platform: 'cli',
        }
      : { email, password, deviceName: 'CLI Importer', platform: 'cli' };

  const authRes = await jsonRequest(`${opts.api}${authPath}`, {
    method: 'POST',
    body: JSON.stringify(authBody),
  });
  if (!authRes.ok || !authRes.data?.token) {
    throw new Error(
      `Autentikasi gagal (${authRes.status}): ${authRes.data?.message ?? authRes.data?.error ?? 'Error'}`,
    );
  }

  const { token, store, device } = authRes.data;
  console.log(`\nTerhubung ke toko "${store.name}" (${store.email}).`);

  const plan = buildImportPlan(csvText, {
    storeId: store.id,
    deviceId: device.id,
    duplicates: opts.duplicates,
  });

  const chunks = [];
  for (let i = 0; i < plan.ops.length; i += opts.chunkSize) {
    chunks.push(plan.ops.slice(i, i + opts.chunkSize));
  }
  if (chunks.length > 0 && opts.startBatch > chunks.length) {
    throw new Error(
      `--start-batch (${opts.startBatch}) melebihi jumlah batch (${chunks.length}).`,
    );
  }

  const startedAt = Date.now();
  let totalApplied = 0;
  let totalSkipped = 0;
  let totalDuplicates = 0;
  let totalRejected = 0;

  try {
    for (let i = opts.startBatch - 1; i < chunks.length; i += 1) {
      const result = await pushChunkWithRetry(opts.api, token, chunks[i]);
      totalApplied += result.applied ?? 0;
      totalSkipped += result.skipped ?? 0;
      totalDuplicates += result.duplicates ?? 0;
      totalRejected += result.rejected ?? 0;
      stdout.write(
        `\rMengunggah batch ${i + 1}/${chunks.length} (applied: ${totalApplied}, rejected: ${totalRejected})`,
      );
      if (opts.delayMs > 0 && i < chunks.length - 1) {
        await new Promise((r) => setTimeout(r, opts.delayMs));
      }
    }
    stdout.write('\n');
  } finally {
    // Cabut sesi perangkat sementara CLI agar daftar perangkat toko tetap bersih.
    await jsonRequest(`${opts.api}/auth/logout`, {
      method: 'POST',
      headers: { Authorization: `Bearer ${token}` },
    }).catch(() => {});
  }

  const elapsedSec = ((Date.now() - startedAt) / 1000).toFixed(1);
  console.log(
    `\nSelesai dalam ${elapsedSec} detik! ` +
      `Applied: ${totalApplied}, Skipped: ${totalSkipped}, ` +
      `Duplicate: ${totalDuplicates}, Rejected: ${totalRejected}.`,
  );
  console.log(
    'Sekarang buka aplikasi ECO POS -> Menu -> Akun & Perangkat -> Masuk dengan email & kata sandi yang sama.',
  );
}

const isEntrypoint =
  process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href;
if (isEntrypoint) {
  main().catch((error) => {
    console.error(`\n[ERROR] ${error instanceof Error ? error.message : String(error)}`);
    process.exit(1);
  });
}
