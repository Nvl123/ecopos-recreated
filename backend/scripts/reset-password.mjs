#!/usr/bin/env node
import { pbkdf2Sync, randomBytes, randomUUID } from 'node:crypto';
import { unlinkSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join, resolve } from 'node:path';
import { execFileSync } from 'node:child_process';
import { stdin, stdout } from 'node:process';
import { createInterface } from 'node:readline/promises';
import { fileURLToPath, pathToFileURL } from 'node:url';

export const PBKDF2_ITERATIONS = 100_000;
const PBKDF2_KEY_BYTES = 32;
const DEFAULT_DB_NAME = 'ecopos-db';
const EMAIL_PATTERN = /^[^\s@]+@[^\s@]+\.[^\s@]+$/;

/**
 * Generates a PBKDF2-SHA256 password hash compatible with
 * `verifyPassword()` in `backend/src/lib/crypto.ts`:
 * `pbkdf2$<iterations>$<base64url(salt)>$<base64url(hash)>`.
 */
export function hashPasswordNode(password, options = {}) {
  const saltBuf = options.salt
    ? Buffer.from(options.salt)
    : randomBytes(16);
  const hashBuf = pbkdf2Sync(
    String(password),
    saltBuf,
    PBKDF2_ITERATIONS,
    PBKDF2_KEY_BYTES,
    'sha256',
  );
  return `pbkdf2$${PBKDF2_ITERATIONS}$${saltBuf.toString('base64url')}$${hashBuf.toString('base64url')}`;
}

/**
 * Escapes a string value for safe use inside a single-quoted SQL literal.
 */
export function escapeSqlString(value) {
  return String(value).replaceAll('\0', '').replaceAll("'", "''");
}

export function buildFindStoreSql(email) {
  const normalized = String(email ?? '').trim().toLowerCase();
  return `SELECT id, name, email FROM stores WHERE lower(email) = '${escapeSqlString(normalized)}' LIMIT 1;`;
}

export function buildUpdatePasswordSql(
  storeId,
  passwordHash,
  nowMs = Date.now(),
  revokeDevices = false,
) {
  const ts = Math.trunc(nowMs);
  const safeStoreId = escapeSqlString(storeId);
  const safeHash = escapeSqlString(passwordHash);
  const lines = [
    `UPDATE stores SET password_hash = '${safeHash}', updated_at = ${ts} WHERE id = '${safeStoreId}';`,
  ];
  if (revokeDevices) {
    lines.push(
      `UPDATE devices SET revoked_at = ${ts} WHERE store_id = '${safeStoreId}' AND revoked_at IS NULL;`,
    );
  }
  return lines.join('\n');
}

export function parseWranglerD1Json(stdoutText) {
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

export function parseArgs(argv) {
  const opts = {
    email: '',
    db: DEFAULT_DB_NAME,
    local: false,
    revokeDevices: false,
    help: false,
  };

  for (let i = 0; i < argv.length; i += 1) {
    const arg = argv[i];
    if (arg === '--local') {
      opts.local = true;
    } else if (arg === '--remote') {
      opts.local = false;
    } else if (arg === '--revoke-devices') {
      opts.revokeDevices = true;
    } else if (arg === '--help' || arg === '-h') {
      opts.help = true;
    } else if (arg === '--email' && argv[i + 1]) {
      opts.email = argv[++i].trim();
    } else if (arg === '--db' && argv[i + 1]) {
      opts.db = argv[++i].trim();
    } else {
      throw new Error(`Argumen tidak dikenal: ${arg}`);
    }
  }
  return opts;
}

function printHelp() {
  console.log(`
ECO POS — Reset Kata Sandi Akun Toko (Admin CLI)

Penggunaan:
  node scripts/reset-password.mjs [opsi]

Opsi:
  --email <email>     Email akun toko (opsional; akan ditanyakan bila kosong)
  --db <name>         Nama database D1 (default: ${DEFAULT_DB_NAME})
  --local             Jalankan ke D1 lokal (default: --remote)
  --revoke-devices    Cabut semua sesi perangkat aktif setelah reset sandi
  -h, --help          Tampilkan bantuan ini
`);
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
      `Gagal menjalankan perintah Wrangler D1: ${stderr || message}`,
    );
  }
}

function executeWranglerSql(sql, { db = DEFAULT_DB_NAME, local = false } = {}) {
  const backendDir = fileURLToPath(new URL('..', import.meta.url));
  const wranglerBin = resolve(
    backendDir,
    'node_modules/wrangler/bin/wrangler.js',
  );
  const tmpPath = join(tmpdir(), `ecopos-reset-pw-${randomUUID()}.sql`);

  writeFileSync(tmpPath, sql, { encoding: 'utf8', mode: 0o600 });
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
    throw new Error(
      `Gagal menjalankan perintah Wrangler D1: ${stderr || message}`,
    );
  } finally {
    try {
      unlinkSync(tmpPath);
    } catch {
      // Abaikan kegagalan hapus berkas sementara.
    }
  }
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

  return new Promise((resolvePromise, reject) => {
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
          resolvePromise(value);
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

async function promptText(label) {
  const rl = createInterface({ input: stdin, output: stdout });
  try {
    return (await rl.question(label)).trim();
  } finally {
    rl.close();
  }
}

async function main() {
  const opts = parseArgs(process.argv.slice(2));
  if (opts.help) {
    printHelp();
    return;
  }

  let email = opts.email;
  if (!email) {
    email = await promptText('Email Akun Toko: ');
  }
  const normalizedEmail = email.trim().toLowerCase();
  if (!EMAIL_PATTERN.test(normalizedEmail)) {
    throw new Error(`Format email tidak valid: "${email}".`);
  }

  const targetLabel = opts.local ? `lokal (${opts.db})` : `remote (${opts.db})`;
  console.log(`Mencari toko di D1 ${targetLabel}...`);
  const lookupRes = executeWranglerSqlCommand(buildFindStoreSql(normalizedEmail), {
    db: opts.db,
    local: opts.local,
  });
  const rows = lookupRes[0]?.results ?? [];
  const store = rows[0];
  if (!store || !store.id) {
    throw new Error(
      `Akun toko dengan email "${normalizedEmail}" tidak ditemukan di database D1.`,
    );
  }

  console.log(`Toko ditemukan: "${store.name}" (${store.email})`);

  const password = await promptSecret('Kata Sandi Baru (min. 8 karakter): ');
  if (password.length < 8 || password.length > 200) {
    throw new Error('Kata sandi baru harus terdiri dari 8–200 karakter.');
  }
  const confirmation = await promptSecret('Konfirmasi Kata Sandi Baru: ');
  if (password !== confirmation) {
    throw new Error('Konfirmasi kata sandi tidak cocok.');
  }

  const passwordHash = hashPasswordNode(password);
  const updateSql = buildUpdatePasswordSql(
    store.id,
    passwordHash,
    Date.now(),
    opts.revokeDevices,
  );
  executeWranglerSql(updateSql, { db: opts.db, local: opts.local });

  console.log(
    `\nBerhasil! Kata sandi untuk toko "${store.name}" (${store.email}) telah diperbarui.`,
  );
  if (opts.revokeDevices) {
    console.log(
      'Semua sesi perangkat aktif telah dicabut; silakan masuk ulang di setiap perangkat.',
    );
  }
}

const isEntrypoint =
  process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href;
if (isEntrypoint) {
  main().catch((error) => {
    console.error(
      `\n[ERROR] ${error instanceof Error ? error.message : String(error)}`,
    );
    process.exit(1);
  });
}
