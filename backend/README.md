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
    sync.ts         # REST API sinkronisasi (/sync/push & /sync/pull)
    media.ts        # Upload/download/hapus gambar produk & logo ke R2
    schema.ts       # Daftar tabel cloud & sinkronisasi D1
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

Endpoint Sync & Media (Fase 3.4, wajib Bearer token):
- `POST /sync/push` - terima batch `ops` (maks. `MAX_SYNC_BATCH_SIZE` = 500), idempoten via `opId` (`sync_processed_ops`), LWW untuk master data (tanpa menimpa `stock` pada update metadata), append-only untuk transaksi/`stock_movements`
- `GET /sync/pull?since=<ms>&cursor=<cursor>&limit=500` - ambil perubahan terpaginasi berbasis `server_updated_at` urut parent → child
- `POST /media/upload` - upload gambar JPEG/PNG/WebP (`multipart/form-data` atau binary raw, `?purpose=product|logo|general`, maks. 5 MB / 2 MB logo, validasi magic bytes) ke Cloudflare **R2**
- `GET /media/:key` - unduh gambar/arsip milik toko aktif dari **R2**
- `DELETE /media/:key` - hapus gambar/arsip dari **R2** dan metadata `media_objects`
- `POST /exports` - arsipkan berkas `.xlsx` hasil ekspor transaksi ke **R2** (wajib Bearer token, `Content-Type: application/vnd.openxmlformats-officedocument.spreadsheetml.sheet`, maks. 10 MB)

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

## Impor Massal CSV dari PC

Untuk mengunggah katalog besar (mis. `hasil.csv` berisi 5.236 produk) langsung ke Cloudflare D1 tanpa lewat HP:

```bash
cd backend
# Cek hasil parsing terlebih dahulu (tanpa login / tanpa mengirim data)
npm run import:csv -- --file "C:\Users\ASUS\Documents\GitHub\ecopos-database\hasil.csv" --dry-run

# Rekomendasi untuk 5.000+ produk: mode langsung D1 via Wrangler SQL (cepat & bebas error 503 Worker)
npm run import:csv -- --file "C:\Users\ASUS\Documents\GitHub\ecopos-database\hasil.csv" --duplicates keep-all --direct-d1 --email nama@toko.com

# Mode HTTP API (default chunk 25, delay 250ms, retry 6x, mendukung resume --start-batch)
npm run import:csv -- --file "C:\Users\ASUS\Documents\GitHub\ecopos-database\hasil.csv" --chunk-size 25 --delay-ms 250 --start-batch 1
```

Tambahkan `--duplicates keep-all` bila ingin mempertahankan semua baris tanpa SKU yang namanya kembar (default: `dedup`, mengambil baris terbaru). Pada mode `--direct-d1`, akun toko harus sudah terdaftar terlebih dahulu; nilai `stock` produk yang sudah ada dipertahankan saat konflik (selaras dengan `POST /sync/push`). Pada mode HTTP, sesi sementara CLI otomatis di-logout setelah selesai.

## Reset Kata Sandi Akun Toko (Admin CLI)

Jika pemilik toko lupa kata sandi, perbarui `password_hash` langsung di Cloudflare D1 (kompatibel dengan `PBKDF2-SHA256` di `src/lib/crypto.ts`):

```bash
cd backend
npm run reset:password -- --email nama@toko.com

# Opsional: cabut seluruh sesi perangkat aktif setelah reset kata sandi
npm run reset:password -- --email nama@toko.com --revoke-devices
```

Tambahkan `--local` bila menargetkan database D1 lokal (`wrangler dev`). Script meminta kata sandi baru secara tersembunyi di terminal dan tidak pernah mencatat kata sandi maupun hash ke log.
