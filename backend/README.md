# ECO POS Backend (Cloudflare Workers + D1 + R2)

Backend pusat multi-perangkat untuk **ECO POS** menggunakan **Cloudflare Workers** (`TypeScript` + `Hono`), **D1** (SQLite serverless 5 GB free), dan **R2** (object storage 10 GB free, 0 egress).

Strategi sinkronisasi: **Opsi 1 (Near-Realtime)** — push saat ada perubahan lokal, pull saat aplikasi dibuka/resume, polling ringan berkala, dan tombol/refresh manual.

## Struktur

```text
backend/
  src/
    index.ts        # Entrypoint Cloudflare Worker
    app.ts          # Hono app (middleware, /, /health, error handler)
    auth.ts         # Auth & pairing perangkat (register/login, pairing code, revoke)
    types.ts        # Tipe binding Env (DB, MEDIA_BUCKET, vars, secret)
    lib/crypto.ts   # PBKDF2 password hashing, SHA-256 token hash, JWT HS256
  migrations/       # Migrasi SQL D1 (mulai Fase 3.2: 0001_init.sql)
  test/             # Unit test API (Vitest)
  wrangler.toml     # Konfigurasi Worker, binding D1 & R2
  .dev.vars.example # Template secret lokal (jangan commit .dev.vars)
```

## Pengembangan Lokal

```bash
cd backend
npm install
copy .dev.vars.example .dev.vars   # isi JWT_SECRET acak untuk lokal
npm run typecheck                  # cek tipe TypeScript
npm test                           # jalankan Vitest
npm run dev                        # jalankan Wrangler dev lokal (D1 & R2 lokal)
```

Cek endpoint lokal:
- `GET http://127.0.0.1:8787/` - metadata service API
- `GET http://127.0.0.1:8787/health` - probe binding **D1** dan **R2**

Endpoint Auth & Pairing (Fase 3.3, body/response JSON):
- `POST /auth/register` - daftar akun toko + perangkat pertama, balikan `token` sesi
- `POST /auth/login` - masuk akun toko (mendaftarkan perangkat ini ke `store_id` yang sama)
- `GET /auth/me` - profil toko & perangkat aktif (Bearer token)
- `POST /auth/logout` - cabut perangkat saat ini
- `POST /devices/pairing-codes` - buat kode pairing 6 karakter (berlaku 1–60 menit)
- `POST /devices/pair` - hubungkan perangkat baru memakai kode pairing
- `GET /devices` - daftar perangkat toko beserta status aktif/dicabut
- `DELETE /devices/:id` - revoke perangkat yang hilang/dicabut

## Setup Cloud Cloudflare (Saat Siap Deploy)

1. Login ke akun Cloudflare:
   ```bash
   npx wrangler login
   ```
2. Buat database **D1** dan bucket **R2**:
   ```bash
   npm run cf:d1:create   # salin database_id ke wrangler.toml
   npm run cf:r2:create   # membuat bucket ecopos-media
   ```
3. Terapkan migrasi D1 (setelah **Fase 3.2**):
   ```bash
   npm run cf:d1:migrate:local
   npm run cf:d1:migrate:remote
   ```
4. Simpan secret produksi (jangan ditulis di `wrangler.toml` / Git):
   ```bash
   npx wrangler secret put JWT_SECRET
   ```
5. Deploy Worker:
   ```bash
   npm run deploy
   ```
