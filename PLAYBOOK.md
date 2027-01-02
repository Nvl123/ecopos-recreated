# ECO POS — Backend Playbook & Checkpoint

Panduan teknis dan papan checkpoint bertahap untuk membangun backend **multi-perangkat terpusat (Cloudflare Workers + D1 + R2)** dengan fondasi **Offline-First SQLite Lokal** pada proyek Flutter **ECO POS**.

---

## 1. Cara Pakai Playbook & Aturan Checkpoint

### Legenda Status
- `[x]` — **Selesai & terverifikasi** (kode sudah jalan, lolos `flutter analyze`, `flutter test`, dan *Definition of Done*).
- `[-]` — **Sedang dikerjakan**.
- `[ ]` — **Belum dimulai**.

### Aturan Eksekusi Setiap Sub-Fase
1. Kerjakan **berurutan** sesuai ketergantungan fase agar tidak perlu refactor berulang.
2. Tambahkan paket pihak ketiga **hanya saat fasenya dikerjakan** (jaga `pubspec.yaml` tetap ramping).
3. Sebelum menandai `[x]`, pastikan:
   - `flutter analyze` → **No issues found!**
   - `flutter test` → **All tests passed!** (termasuk unit test baru untuk logika di sub-fase tersebut).
   - Kriteria **Definition of Done (DoD)** fase terpenuhi.
4. Setelah selesai, perbarui checklist di Bagian 5, progress per fase & **Total Penyelesaian Proyek** (persentase keseluruhan + progress bar + baris `TOTAL`) di Bagian 2, tambahkan baris di **Log Checkpoint** (Bagian 7), lalu lakukan commit jika diminta.

### Panduan Wajib untuk AI / Model (Aturan Update Persentase)

Setiap kali sebuah sub-fase selesai (`[x]`) atau item sub-fase di Bagian 5 ditambah/dihapus, AI/model **WAJIB** memperbarui keempat bagian berikut secara konsisten dalam giliran yang sama:

1. Checkbox sub-fase terkait di **Bagian 5** (`[ ]` / `[-]` → `[x]`).
2. Kolom `Status` & `Progress` baris fase terkait di **Bagian 2** (`**XX%** (selesai/total)`).
3. Banner **Total Penyelesaian Proyek**, progress bar 20 blok, dan baris **`TOTAL`** di **Bagian 2**.
4. Satu baris baru di **Log Checkpoint** (**Bagian 7**).

**Rumus perhitungan eksak (jangan diperkirakan):**
- Hitung **hanya** checkbox sub-fase bernomor (`0.1`–`6.3`) di Bagian 5.
- Persentase per fase: `round(selesai_fase / total_fase * 100)% (selesai_fase/total_fase)`.
- Persentase keseluruhan proyek: `(total_selesai / total_subfase) * 100`, dibulatkan **1 angka di belakang koma** (saat ini `29 / 36 = 80.6%`).
- Progress bar 20 blok: `filled = round(persentase / 5)` blok `█` diikuti `(20 - filled)` blok `░` (saat ini `round(80.6 / 5) = 16` blok `█` dan `4` blok `░`).
- Jumlah fase penuh: hitung jumlah fase yang sudah mencapai `100%` dari total `7` fase (saat ini `5/7`).
- Status fase: `Belum mulai` jika `0%`, `Berjalan` jika `1%–99%`, `Selesai` jika `100%`. Status baris `TOTAL`: `Selesai` hanya jika seluruh sub-fase `[x]` (`100.0%`).
- **Jangan** menandai `[x]` atau menaikkan persentase sebelum `flutter analyze` (`No issues found!`) dan `flutter test` (semua lulus) benar-benar berhasil.

---

## 2. Dashboard Progress

> **Total Penyelesaian Proyek:** **86.1%** (`31/36` sub-fase selesai · `5/7` fase penuh)  
> Progress: `[█████████████████░░░] 86.1%`

| Fase | Judul | Status | Progress | Ketergantungan |
| --- | --- | --- | --- | --- |
| **Fase 0** | Rekreasi UI Flutter (30 Layar) | Selesai | **100%** (8/8) | — |
| **Fase 1** | Database Lokal & Repository Layer (Offline-First) | Selesai | **100%** (6/6) | Fase 0 |
| **Fase 2** | Logika Bisnis Kasir Lengkap (Core POS Engine) | Selesai | **100%** (7/7) | Fase 1 |
| **Fase 3** | Backend Pusat Cloudflare (Workers + D1 + R2) & Multi-Device Sync | Selesai | **100%** (6/6) | Fase 1, Fase 2 |
| **Fase 4** | Impor & Ekspor Excel (XLSX) | Selesai | **100%** (2/2) | Fase 2 |
| **Fase 5** | Integrasi Hardware & Fitur Native Android | Berjalan | **50%** (2/4) | Fase 2, Fase 3 |
| **Fase 6** | Pencadangan, Tema Dinamis & Rilis Produksi | Belum mulai | **0%** (0/3) | Fase 3, Fase 5 |
| **TOTAL** | **Keseluruhan Proyek (Fase 0 – Fase 6)** | **Berjalan** | **86.1%** (31/36) | 5/7 fase penuh |

---

## 3. Arsitektur Target (Multi-Perangkat Terpusat — Cloudflare Stack)

Karena seluruh perangkat kasir harus berbagi **satu pusat data yang sama** (produk, stok, riwayat transaksi, pelanggan, pengaturan), backend menggunakan ekosistem **Cloudflare** yang hemat biaya dan bebas *egress fee*:

- **Cloudflare R2 (Free Tier 10 GB, 0 egress fee)** — *Object storage* untuk file biner: gambar produk, logo toko struk, arsip snapshot backup database, dan file ekspor `.xlsx`.
- **Cloudflare D1 (Free Tier 5 GB, SQLite serverless)** — Database relasional pusat untuk seluruh data terstruktur (produk, kategori, stok, transaksi, pelanggan, diskon, pengaturan) agar query laporan, filter tanggal, dan sinkronisasi multi-perangkat tetap cepat dan konsisten. *(R2 tidak cocok dipakai langsung untuk query relasional & transaksi stok konkuren.)*
- **Cloudflare Workers (TypeScript + Hono)** — REST API penghubung untuk autentikasi/pairing perangkat, endpoint `sync/push` & `sync/pull`, serta upload/download aman ke R2.
- **SQLite Lokal (`drift`) + `sync_outbox` di HP** — Aplikasi tetap **offline-first**: input kasir berjalan instan tanpa menunggu sinyal internet. Setiap perubahan masuk ke antrean `sync_outbox` dan disinkronkan otomatis ke Cloudflare D1/R2 saat internet tersedia.

```mermaid
flowchart LR
  subgraph DeviceA["HP Kasir A (Flutter)"]
    UIA["UI & EcoState"] --> DBA["SQLite Lokal (drift) + sync_outbox"]
  end

  subgraph DeviceB["HP Kasir B (Flutter)"]
    UIB["UI & EcoState"] --> DBB["SQLite Lokal (drift) + sync_outbox"]
  end

  subgraph CF["Cloudflare Cloud (Pusat Data)"]
    API["Cloudflare Workers API (Hono / TypeScript)"]
    D1["Cloudflare D1 (SQLite Pusat - 5 GB Free)"]
    R2["Cloudflare R2 (Object Storage - 10 GB Free)"]
    API --> D1
    API --> R2
  end

  DBA <-->|"Sync Push/Pull (HTTPS JSON)"| API
  DBB <-->|"Sync Push/Pull (HTTPS JSON)"| API
  UIA -.->|"Upload/Cache Gambar & Backup"| R2
  UIB -.->|"Upload/Cache Gambar & Backup"| R2
```

---

## 4. Rancangan Skema Database & Strategi Sinkronisasi

### Kolom Standar Sinkronisasi (wajib di semua tabel yang disinkronkan)
- `id` (`TEXT PRIMARY KEY`) — UUID v4 yang dibuat di perangkat agar tidak pernah bentrok antar HP.
- `store_id` (`TEXT`) — Pemisah data antar toko (di D1).
- `updated_at` (`INTEGER`) — Timestamp UTC milidetik (untuk *delta pull* & resolusi konflik).
- `deleted_at` (`INTEGER NULL`) — *Soft delete* agar penghapusan ikut tersinkronisasi ke perangkat lain.
- `device_id` (`TEXT`) — ID perangkat asal perubahan.

### Daftar Tabel Inti

| Tabel | Fungsi Utama | Strategi Konflik |
| --- | --- | --- |
| `app_settings` | Pengaturan umum, struk, biaya/pajak, antrian, invoice | LWW (`updated_at`) |
| `categories` | Kategori produk, warna, urutan drag-and-drop | LWW (`updated_at`) |
| `units` | Satuan ukur (`pcs`, `kg`, dll.) & flag pecahan | LWW (`updated_at`) |
| `payment_methods` | Daftar metode pembayaran (`Cash` dilindungi) | LWW (`updated_at`) |
| `products` | Data produk: `name`, `sku` (nullable), `barcode`, `category_id`, `sales_price`, `product_cost`, `warning_limit`, `unit`, `featured`, `unlimited` (`!track_stock`), `image_key` (R2). Index pada `(name)`, `(sku)`, `(barcode)`, `(category_id)` untuk 5.000+ produk. | LWW (`updated_at`) |
| `product_variants` | Varian produk (`parent_product_id`, `parent_sku`, `name`, `sku`, `barcode`, `sales_price`, `product_cost`, `warning_limit`, `unit`, `unlimited`, `image_key`) | LWW (`updated_at`) |
| `product_wholesales` | Harga grosir bertingkat (`parent_sku`, `product_id`, `variant_id`, `minimum_qty`, `sales_price`) | LWW (`updated_at`) |
| `product_options` | Pilihan tambahan / add-on produk (`parent_sku`, `product_id`, `title`, `name`, `sales_price`, `product_cost`) | LWW (`updated_at`) |
| `customers` | Data pelanggan, telepon, email, barcode, alamat | LWW (`updated_at`) |
| `discounts` | Diskon tetap/persen, kode promo, flag per-produk | LWW (`updated_at`) |
| `discount_products` | Relasi many-to-many diskon ↔ produk | LWW (`updated_at`) |
| `transactions` | Transaksi penjualan, pengeluaran, dan pendapatan manual | Append-only + idempotency key |
| `transaction_items` | Snapshot item, harga saat transaksi, qty, opsi, diskon | Append-only (mengikuti transaksi) |
| `transaction_payments` | Riwayat pembayaran / cicilan untuk status Belum Lunas | Append-only |
| `stock_movements` | Buku besar delta stok (`+restock`, `-sale`, `±adjust`) | Append-only (jumlah delta) |
| `active_carts` | Keranjang aktif & draft transaksi (lokal di HP) | Lokal perangkat saja |
| `printers` | Printer Bluetooth tersimpan & lebar kertas (lokal di HP) | Lokal perangkat saja |
| `sync_outbox` | Antrean operasi lokal yang belum terkirim ke server | Lokal perangkat saja |

> **Kenapa stok memakai `stock_movements` (delta)?**  
> Jika HP A menjual 2 pcs dan HP B menjual 1 pcs saat sama-sama offline dari stok awal 10, *Last-Write-Wins* akan salah menimpa stok menjadi `8` atau `9`. Dengan mencatat delta `-2` dan `-1`, stok akhir di pusat dan semua perangkat tetap akurat: `10 - 2 - 1 = 7`.

### Format Impor Data Produk (Kompatibel CSV & XLSX 4-Sheet ECO POS)

Acuan riil dari dataset `ecopos-database`: **`ecopos_products.csv`** (**5.193 baris**) dan template **`ecopos.import_product_example.xlsx`** (**4 sheet**):

1. **Sheet `product` / `ecopos_products.csv` (12 kolom):**
   `name`, `sku`, `barcode`, `category`, `sales_price`, `product_cost`, `stock`, `warning_limit`, `unit`, `featured`, `unlimited`, `image`
2. **Sheet `product_variant`:**
   `parent_sku`, `name`, `sku`, `barcode`, `sales_price`, `product_cost`, `stock`, `warning_limit`, `unit`, `unlimited`, `image`
3. **Sheet `product_wholesale`:**
   `parent_sku`, `minimum_qty`, `sales_price`
4. **Sheet `product_option`:**
   `parent_sku`, `title`, `name`, `sales_price`, `product_cost`

**Aturan Parsing & Edge-Case Data Riil (`5.193` produk):**
- **`sku` boleh kosong** (terdapat **872 produk** tanpa SKU di CSV riil) → `id` tetap UUID v4; upsert mencocokkan `sku` jika terisi, dan fallback ke `name` jika `sku` kosong.
- **`sales_price` & `product_cost`**: wajib dukung format ribuan berkoma (`"1,500"`, `"118,000"`) maupun desimal (`19.99`).
- **`unlimited` (`yes`/`no`) ↔ `track_stock = !unlimited`**; **`featured` (`yes`/`no`)**. (Di CSV riil saat ini seluruh baris `unlimited=yes`, `featured=no`, `stock=0`, `warning_limit=0`, `barcode` & `image` kosong.)
- **`category` kosong** (4.827 baris) → map ke `'Tanpa Kategori'`. Kategori/satuan baru yang ada di file (`rokok`, `minuman`, `mie`, `Hanbody`, `Kw`, `Wals`, `pcs`, `dus`) otomatis dibuat jika belum ada di tabel `categories`/`units`.
- **`warning_limit`**: memicu ikon peringatan kuning di **Mode Stok** bila `track_stock == true` dan `stock <= warning_limit`.

---

## 5. Checklist Bertahap (Checkpoint per Fase)

### Fase 0 — Rekreasi UI Flutter (30 Layar)
- [x] **0.1** Palet warna, tipografi Roboto terbundel (`assets/fonts/`), `EcoScaffold` & komponen reusable (`lib/theme.dart`, `lib/widgets/common.dart`, `lib/widgets/artwork.dart`).
- [x] **0.2** Tab utama: **Beranda**, **Produk** (+ **Mode Stok**), **Hari Ini**, **Laporan**, **Menu**.
- [x] **0.3** Alur transaksi: **Tambah Transaksi**, **Rincian/Checkout** (3 tab), **Pembayaran Sukses**, dialog **Struk**, **Detail Transaksi** (3 tab).
- [x] **0.4** Manajemen produk & riwayat: **Ubah/Tambah Produk** (3 tab), **Kategori** (reorderable), **Ekspor Data**, **Saring**.
- [x] **0.5** **Pengaturan** lengkap: dialog **Urutkan** (6 opsi), **Mata Uang** (searchable sheet), **Tema**, **Struk** (4 tab + preview), **Perhitungan Biaya**, **Nomor Antrian**, **Nomor Invoice**.
- [x] **0.6** Menu pendukung: **Pelanggan**, **Tambah/Ubah Pelanggan**, **Impor Kontak**, **Diskon**, **Tambah/Ubah Diskon** (2 tab), **Satuan** (dialog Pecahan), **Jenis Pembayaran**, **Cadangkan**, **Impor Produk**, **Printer**, **Pertanyaan Umum (FAQ)**.
- [x] **0.7** Fix Gradle Wrapper (`gradle-9.5.1-bin.zip`) untuk build APK Android & lulus `flutter analyze` + 3 suite `flutter test`.
- [x] **0.8** Inisialisasi & push repositori ke GitHub (`https://github.com/Nvl123/ecopos-recreated`).

---

### Fase 1 — Database Lokal & Repository Layer (Offline-First Foundation)
- [x] **1.1** Tambahkan `drift`, `sqlite3_flutter_libs`, `path_provider`, `uuid`, `path` (plus `drift_dev`, `build_runner` di dev_dependencies) dan buat definisi tabel SQLite (`lib/data/local/app_database.dart`) termasuk `warning_limit`, `product_variants`, `product_wholesales`, `product_options` (`title`, `product_cost`), serta **index** `(name)`, `(sku)`, `(barcode)`, `(category_id)` untuk performa 5.000+ produk.
- [x] **1.2** Buat layer `Repository` (`lib/data/repositories/`) untuk `Product`, `Category`, `Unit`, `PaymentMethod`, `Customer`, `Discount`, `Transaction`, `Settings`, dan `Cart` (termasuk operasi *batch insert/upsert* dalam satu transaksi SQLite untuk impor 5.000+ baris).
- [x] **1.3** Siapkan seeder awal yang hanya dijalankan sekali ketika database masih kosong (bisa diaktifkan/dimatikan lewat flag demo).
- [x] **1.4** Migrasi `EcoState` agar membaca & menulis melalui repository (bukan list hardcoded in-memory), dan ganti judul statis `Produk (4327)` menjadi jumlah dinamis `Produk (N)`.
- [x] **1.5** Simpan **Keranjang Aktif** dan **Draft Transaksi** (`save` icon di Tambah Transaksi & Checkout) ke `active_carts`.
- [x] **1.6** Tambah unit test CRUD untuk setiap repository & pastikan seluruh widget test tetap hijau.

**Definition of Done Fase 1:**
- Menutup lalu membuka ulang aplikasi **tidak menghilangkan** produk, kategori, pelanggan, diskon, pengaturan, keranjang, maupun transaksi.
- `flutter analyze` bersih dan seluruh unit test + widget test lulus.

---

### Fase 2 — Logika Bisnis Kasir Lengkap (Core POS Engine)
- [x] **2.1** Form **Pengeluaran** & **Pendapatan** manual dari Beranda (tersimpan di `transactions`, muncul di tab **Hari Ini** sesuai filter `Tipe`, dan masuk ke perhitungan **Laporan**).
- [x] **2.2** Mesin kalkulasi Checkout nyata (`lib/domain/pricing_calculator.dart`):
  - Diskon Tetap & Persen (seluruh keranjang maupun per produk terpilih via `discount_products`).
  - Biaya Pengiriman & Biaya Layanan (%).
  - Pajak (%): *eksklusif* vs *inklusif*, opsi *sertakan pengiriman/layanan dalam pajak*, opsi *hitung pajak sebagai pendapatan*.
  - Perhitungan Harga Modal & Laba bersih nyata per item dan per transaksi.
- [x] **2.3** Status transaksi **Belum Lunas** (kasbon / DP < Total Akhir) + input pelunasan/cicilan di `transaction_payments` & tampil di tab `RIWAYAT` Detail Transaksi.
- [x] **2.4** Buku besar stok (`stock_movements`): potong stok otomatis saat jual, restock otomatis saat batal (mengikuti toggle `Pembatalan transaksi mengisi kembali stok`), dan pencatatan penyesuaian manual dari **Mode Stok**.
- [x] **2.5** Generator **Nomor Invoice** (`Bawaan`, `Tanggal + Urutan`, `Angka Urut`) & **Nomor Antrian** (reset otomatis sesuai jadwal `Harian` / `Mingguan` / `Bulanan` dan `Waktu` reset).
- [x] **2.6** Dukungan **satuan pecahan** (`Pecahan` di menu Satuan → qty desimal seperti `1.5 kg`), **angka desimal harga** (`useDecimal`), **varian produk**, dan **harga grosir**.
- [x] **2.7** Perhitungan **Laporan** nyata untuk semua periode (`Hari Ini`, `Minggu Lalu`, `Bulan Ini`, filter custom), termasuk `Unsettled`, `Pendapatan`, `Pengeluaran`, `Laba`, serta halaman drill-down Produk & Kategori Terlaku.

**Definition of Done Fase 2:**
- Tersedia unit test menyeluruh untuk seluruh kombinasi diskon, pengiriman, layanan, pajak inklusif/eksklusif, laba, restock, generator invoice, dan reset antrian.
- Seluruh layar checkout, detail transaksi, hari ini, dan laporan memakai data real dari database.

---

### Fase 3 — Backend Pusat Cloudflare (Workers + D1 + R2) & Multi-Device Sync
- [x] **3.1** Buat folder `backend/` berisi proyek **Cloudflare Workers** (TypeScript + Hono + Wrangler), buat database **D1** dan bucket **R2** (free tier 10 GB) beserta binding di `wrangler.toml`.
- [x] **3.2** Tulis migrasi SQL D1 (`backend/migrations/0001_init.sql`) sesuai skema di Bagian 4.
- [x] **3.3** Implementasi **Auth & Pairing Perangkat**:
  - Registrasi/login akun toko + token sesi (disimpan aman di `flutter_secure_storage`).
  - Tambah/hubungkan perangkat kasir baru ke `store_id` yang sama & revoke perangkat bila hilang.
- [x] **3.4** Implementasi REST API di Workers:
  - `POST /sync/push` — menerima batch `sync_outbox` (dipecah per chunk 200–500 baris agar impor 5.193+ produk aman dari limit request/D1), idempotent via UUID, menerapkan LWW untuk master data dan append-only untuk transaksi/`stock_movements`.
  - `GET /sync/pull?since=<timestamp>&cursor=<id>&limit=500` — mengembalikan perubahan terbaru secara terpaginasi sejak sinkronisasi terakhir.
  - `POST /media/upload` & `GET /media/:key` — upload/download gambar produk & logo toko ke **Cloudflare R2** (validasi ukuran & MIME type).
- [x] **3.5** Implementasi **Sync Engine** di Flutter (`lib/data/sync/`):
  - Setiap mutasi lokal di repository otomatis menulis entri ke `sync_outbox`.
  - Deteksi koneksi (`connectivity_plus`), auto-sync saat online/resume aplikasi, *pull-to-refresh* / tombol sync manual, retry backoff saat gagal.
  - Tambahkan indikator status sinkronisasi (Tersinkron / Menunggu / Offline) di UI & halaman akun/pairing toko.
- [x] **3.6** Uji skenario konkuren 2 perangkat:
  - Transaksi dari HP A muncul di HP B.
  - Penjualan offline simultan dari HP A & HP B menghasilkan stok akhir yang tepat saat keduanya kembali online.

**Definition of Done Fase 3:**
- Dua perangkat berbeda berbagi 1 data pusat di Cloudflare D1/R2 tanpa duplikasi transaksi maupun kehilangan perubahan stok.
- Mode offline tetap berjalan mulus dan otomatis tersinkronisasi saat kembali online.

---

### Fase 4 — Impor & Ekspor Excel (XLSX) & CSV
- [x] **4.1** **Ekspor Data Transaksi** (`ExportDataScreen`): generate file `.xlsx` nyata sesuai rentang tanggal (`Tanggal Awal` – `Tanggal Akhir`), opsi `Masukkan rincian produk pada transaksi`, mengecualikan pengeluaran, lalu simpan/bagikan (`share_plus`) dan opsional arsipkan ke R2.
- [x] **4.2** **Impor Produk** (`ImportScreen`):
  - Tombol `UNDUH CONTOH` menghasilkan file template `.xlsx` 4-sheet sesuai format ECO POS (`product`, `product_variant`, `product_wholesale`, `product_option`).
  - Tombol `CARI` (`file_picker`) mendukung **`.xlsx` (4 sheet)** maupun **`.csv` (12 kolom seperti `ecopos_products.csv`)**.
  - Parser & validator mengikuti aturan di Bagian 4 (format harga `"1,500"` / `19.99`, `sku` boleh kosong, `unlimited`/`featured` `yes`/`no`, auto-create kategori/satuan baru, tanpa formula, batch insert 5.000+ baris).
  - Preview baris valid/error di tab `PRODUK` sebelum menekan `LANJUT` untuk simpan ke SQLite + `sync_outbox` (chunked upload ke D1).

**Definition of Done Fase 4:**
- File `.xlsx` hasil ekspor bisa dibuka rapi di Excel / Google Sheets.
- File template yang diisi lalu diimpor masuk dengan benar ke database lokal dan tersinkronisasi ke perangkat lain.

---

### Fase 5 — Integrasi Hardware & Fitur Native Android
- [x] **5.1** **Kamera Scanner Barcode** (`mobile_scanner`): aktifkan tombol `Pindai` di **Tambah Transaksi**, **Ubah Produk**, dan **Tambah Pelanggan** + efek suara saat `Suara saat memindai` aktif.
- [x] **5.2** **Gambar Produk & Logo Toko** (`image_picker` + kompresi WebP; resize logo toko maks. `300 x 150 px`): simpan cache lokal, tampilkan di daftar/kartu produk & preview struk, lalu upload ke **Cloudflare R2** agar gambar tampil di semua perangkat.
- [ ] **5.3** **Impor Kontak HP Nyata** (`flutter_contacts`): izin runtime Android, baca kontak asli di `ImportContactsScreen`, dan simpan ke tabel `customers`.
- [ ] **5.4** **Printer Thermal Bluetooth ESC/POS (58mm/80mm)**:
  - Scan, pairing, simpan, dan uji cetak di `PrinterScreen` (simpan daftar printer di tabel lokal `printers`).
  - Generator perintah ESC/POS nyata yang menghormati **seluruh** pengaturan `ReceiptSettingsScreen` (`Ukuran Teks`, `Mode Ringkas`, info pelanggan, logo & header toko, `Catatan Kaki`, `Posisi Teks`, style `Nomor Invoice`, `Tanda Tangan`, tanggal cetak, total barang).

**Definition of Done Fase 5:**
- Scan barcode, pilih foto/logo (terlihat di HP lain via R2), impor kontak asli, dan cetak struk ke printer thermal Bluetooth berjalan stabil di perangkat Android fisik (`CPH2333`).

---

### Fase 6 — Pencadangan, Tema Dinamis & Rilis Produksi
- [ ] **6.1** **Cadangkan & Pulihkan** (`BackupScreen`):
  - Upload snapshot database terkompresi (`.json.gz` / `.db.gz`) ke **Cloudflare R2** + metadata waktu & email akun toko.
  - Penjadwalan backup harian otomatis + fitur **Pulihkan** antar perangkat dengan konfirmasi aman.
  - Opsi tambahan: ekspor/impor file backup lokal offline.
- [ ] **6.2** **Tema Dinamis & Mata Uang**:
  - Aktifkan `ThemeMode.system` / `light` / `dark` nyata di `EcoApp` dari pengaturan **Tema**.
  - Format simbol & pemisah desimal mengikuti pengaturan **Mata Uang** dan **Pakai angka desimal**.
- [ ] **6.3** **Hardening & Rilis**:
  - Integration test alur penuh (buat produk → jual → cetak/ekspor → sync).
  - Konfigurasi ikon aplikasi, nama paket final, `keystore` signing release (jangan di-commit!), dan build APK/AAB produksi.

**Definition of Done Fase 6:**
- Restore dari snapshot R2 di instalasi baru memulihkan seluruh data secara utuh.
- APK/AAB release siap digunakan di seluruh perangkat toko.

---

## 6. Rekomendasi Paket per Fase

| Fase | Paket / Stack | Kegunaan |
| --- | --- | --- |
| Fase 1 | `drift`, `sqlite3_flutter_libs`, `path_provider`, `path`, `uuid` (+ `drift_dev`, `build_runner`) | Database SQLite lokal type-safe & UUID |
| Fase 3 (App) | `http` (atau `dio`), `connectivity_plus`, `flutter_secure_storage` | API client, deteksi koneksi, simpan token |
| Fase 3 (Cloud) | `wrangler`, `hono`, Cloudflare **Workers**, **D1**, **R2** | Backend serverless terpusat & storage 10 GB |
| Fase 4 | `excel`, `csv`, `file_picker`, `share_plus` | Baca/tulis `.xlsx` (4-sheet) & `.csv` (12 kolom), pilih & bagikan berkas |
| Fase 5 | `mobile_scanner`, `image_picker`, `flutter_image_compress`, `flutter_contacts`, `print_bluetooth_thermal`, `esc_pos_utils_plus`, `permission_handler`, `cached_network_image` | Barcode, foto/logo R2, kontak HP, printer thermal |
| Fase 6 | `archive`, `workmanager` | Kompresi snapshot backup & jadwal otomatis |

---

## 7. Log Checkpoint

| Tanggal | Commit | Fase | Ringkasan |
| --- | --- | --- | --- |
| 2026-12-27 | `aadfe27` | Fase 0 | Initial commit UI ECO POS, Ubah Produk (3 tab), Mode Stok, Kategori, Ekspor Data, Saring, fix Gradle 9.5.1 |
| 2026-12-29 | `84bcb81` | Fase 0 | Tambah UI Pengaturan: Urutkan, Struk (4 tab), Perhitungan Biaya, Nomor Antrian, Nomor Invoice |
| 2026-12-29 | `b7b6bf7` | Fase 0 | Tambah UI Mata Uang/Tema, Pelanggan/Impor Kontak, Diskon, Pertanyaan Umum (FAQ), Satuan, Jenis Pembayaran |
| 2026-12-30 | — | Playbook | Penyusunan roadmap backend Cloudflare (Workers + D1 + R2) & penyesuaian skema dengan `ecopos_products.csv` (5.193 produk) + template XLSX 4-sheet di `PLAYBOOK.md` |
| 2026-12-30 | — | Fase 1.1 | Setup `drift` SQLite, 18 tabel + 24 index (`tables.dart`, `app_database.dart`, `app_database.g.dart`), helper koneksi lintas-platform, lulus `flutter analyze` & 6/6 `flutter test` |
| 2026-12-30 | — | Fase 1.2 | Implementasi 9 repository + `EcoRepositories` + helper `sync_outbox` + batch upsert 5.200 produk idempoten + 7 unit test baru (`13/13` test lulus) |
| 2026-12-30 | — | Branding | Logo resmi `eco pos`, icon aplikasi Android (legacy + adaptive) & Web, native launch screen, dan `SplashScreen` animasi Flutter |
| 2026-12-30 | — | Fase 1.3 | Implementasi `DatabaseSeeder` idempoten dengan flag `seedDemoData`, sentinel `db_initialized_v1`, dan 4 unit test (`18/18` test lulus) |
| 2026-12-30 | `7842b15` | Fase 1.4 | Migrasi `EcoState` & `main.dart` ke `EcoRepositories` (antrean tulis FIFO + reload SQLite), sinkronisasi `UnitsScreen`, judul dinamis `Produk (N)` + `warningLimit`, serta 2 test baru persistensi & widget SQLite (`20/20` test lulus) |
| 2027-01-01 | - | Fase 1.5 | Persistensi keranjang aktif & draft transaksi ke `active_carts` (`saveCartAsDraft`, `loadDraftToCart`, `deleteDraftCart`), wiring ikon `save` di `AddTransactionScreen`/`CheckoutScreen`, kartu draft di `HomeScreen`, dan 2 test baru (`22/22` test lulus) |
| 2027-01-01 | - | Fase 1.6 | 20 unit test CRUD menyeluruh untuk 9 repository (`Category`, `Unit`, `PaymentMethod`, `Product`, `Customer`, `Discount`, `Transaction`, `Settings`, `Cart`) termasuk soft delete, batch, filter, ledger stok, outbox, dan idempotensi; `flutter analyze` bersih & `42/42` test lulus (termasuk seluruh widget test) |
| 2027-01-01 | `2afbff5` | Fase 2.1 | Form manual **Pengeluaran** & **Pendapatan** dari Beranda (`ManualTransactionScreen`), persistensi `type`/`total` ke `transactions` via `addManualTransaction`, filter `Tipe` di **Hari Ini**, perhitungan Pendapatan/Pengeluaran/Laba/Unsettled di **Laporan**, serta 3 test baru (`flutter analyze` bersih & `45/45` test lulus) |
| 2027-01-01 | - | Fase 2.2 | Implementasi `PricingCalculator` (`lib/domain/pricing_calculator.dart`) untuk diskon tetap/persen (keranjang & per produk), pengiriman, layanan (%), pajak eksklusif/inklusif, `countTaxAsIncome`, harga modal & laba bersih; persistensi penuh di `TransactionRepository`/`EcoState`; wiring UI `CheckoutScreen`, `TransactionDetailScreen`, `ReceiptDialog`, `ReportScreen`; 8 test baru (`53/53` test lulus) |
| 2027-01-01 | - | Fase 2.3 | Transaksi **Belum Lunas** untuk kasbon/DP (`paid < total`), `EcoState.paymentsFor` + `addTransactionPayment` yang mencatat cicilan/pelunasan ke `transaction_payments` via `TransactionRepository.addPayment`, `getAllPayments` untuk reload; dialog tambah pembayaran & ringkasan sisa tagihan di Detail Transaksi, riwayat pembayaran nyata di tab `RIWAYAT`, dukungan checkout parsial (`BAYAR SEBAGIAN`), status/sisa di layar sukses & struk; 2 test baru (`55/55` test lulus) |
| 2027-01-01 | - | Fase 2.4 | Buku besar stok (`stock_movements`): penjualan memotong stok lokal & SQLite serta mencatat `SALE`, pembatalan mengembalikan stok lokal & SQLite dengan `CANCEL_RESTOCK` mengikuti toggle `cancelFillsNote` (idempoten), penyesuaian manual dari Mode Stok dicatat sebagai `MANUAL_ADJUST`; snapshot transaksi saat enqueue agar status batal tidak mendahului create; dialog Ubah Stok memiliki controller sendiri; 4 test baru (`59/59` test lulus) |
| 2027-01-01 | `2cd00b1` | Fase 2.5 | Perbaikan & penyelesaian `InvoiceNumberGenerator` (`Bawaan`, `Tanggal + Urutan`, `Angka Urut`, override manual, pisah `IN`/`EX`) & `QueueNumberScheduler` (`Harian`/`Mingguan`/`Bulanan`/`Tahunan`/`Jangan atur ulang` + `lastQueueResetAt` persisten) di `lib/domain/numbering_generator.dart`; persistensi `queueNumber` di `TransactionRecord`/`TransactionRepository`/`EcoState`; tampilan antrian nyata di Checkout, Sukses, Struk, & Detail Transaksi; 9 test baru (`68/68` test lulus) |
| 2027-01-01 | - | Fase 2.6 | Dukungan **satuan pecahan** (`qty` & `stock` `double`, `formatQty`, `parseFlexibleDouble`, sheet qty desimal), **angka desimal harga** (`useDecimal`), **varian produk** (`ProductVariant`, CRUD di `EditProductScreen`, picker di `AddTransactionScreen`, ledger stok per `variantId`), dan **harga grosir** bertingkat (`ProductWholesale`, `effectiveUnitPrice`, badge `Grosir`); persistensi penuh di `ProductRepository`/`CartRepository`/`TransactionRepository`; 6 test baru (`74/74` test lulus) |
| 2027-01-01 | - | Fase 2.7 | Implementasi `ReportCalculator` (`lib/domain/report_calculator.dart`) untuk periode `Hari Ini`, `Minggu Lalu`, `Bulan Ini`, & `Atur Rentang` (custom); agregasi nyata `Unsettled`, `Pendapatan`, `Pengeluaran`, `Modal`, `Laba`, `topProducts`, & `topCategories`; layar drill-down `ReportTransactionsScreen`, `ReportTopProductsScreen` (pencarian + sort), & `ReportTopCategoriesScreen`; 3 test baru (`77/77` test lulus) — **Fase 2 selesai 100%** |
| 2027-01-02 | - | Fase 3.1 | Scaffold backend Cloudflare Workers (TypeScript + Hono + Wrangler) di `backend/` dengan binding D1 (`DB`) & R2 (`MEDIA_BUCKET`), endpoint `/` & `/health`, 5 Vitest unit test, verifikasi `wrangler deploy --dry-run` & D1 lokal, serta `flutter analyze` bersih & `78/78` `flutter test` lulus |
| 2027-01-02 | - | Fase 3.2 | Migrasi SQL D1 `backend/migrations/0001_init.sql` (20 tabel: 5 cloud auth/pairing/idempotency/media + 15 tabel sinkronisasi dengan `store_id`, `server_updated_at`, & index performa katalog 5.000+ produk), metadata `backend/src/schema.ts`, 5 Vitest test migrasi (`10/10` lulus), apply & smoke test SQL lokal D1 (`SUM(delta) = -3`), serta `flutter analyze` bersih & `78/78` `flutter test` lulus |
| 2027-01-02 | - | Fase 3.3 | Backend auth & pairing perangkat (`backend/src/auth.ts`, `lib/crypto.ts`): register/login akun toko (PBKDF2-SHA256 + JWT HS256), kode pairing 6 karakter berbatas waktu, hubungkan perangkat baru ke `store_id` sama, daftar & revoke perangkat, middleware Bearer token; Flutter `CloudAuthApi`/`CloudAuthController`/`SessionStore` (`flutter_secure_storage`) & layar `AccountScreen` (masuk/daftar/kode pairing, daftar perangkat, cabut, keluar) di menu Lainnya; 8 Vitest test baru (`18/18` lulus), `npm run typecheck` bersih, `flutter analyze` bersih & `93/93` `flutter test` lulus |
| 2027-01-02 | - | Fase 3.4 | REST API sync & media Cloudflare Workers (`backend/src/sync.ts`, `backend/src/media.ts`): `POST /sync/push` (chunk maks. 500, idempoten via `sync_processed_ops`, LWW master data tanpa menimpa `stock` pada update metadata, append-only transaksi/pembayaran/`stock_movements`), `GET /sync/pull` (cursor terpaginasi berbasis `server_updated_at` urut parent → child), `POST /media/upload`, `GET /media/:key`, & `DELETE /media/:key` (R2, MIME JPEG/PNG/WebP + validasi magic bytes, maks. 5 MB / 2 MB logo, isolasi `store_id`); helper `test/memory-r2.ts` + 12 Vitest test baru (`30/30` lulus), `typecheck` bersih, `wrangler deploy --dry-run` OK (`148.51 KiB`), `flutter analyze` bersih & `93/93` `flutter test` lulus |
| 2027-01-02 | - | Fase 3.5 | Sync Engine Flutter **Opsi 1 (Near-Realtime)** di `lib/data/sync/` (`connectivity_plus`, `CloudSyncApi`, `SyncOutboxMapper` hidrasi penuh + chunked push, `SyncPullApplier` tanpa loop outbox & konvergensi stok otoritatif, `SyncController` debounce/resume/polling/backoff/401), wiring `EcoState`/`main.dart`/`RootShell`, `SyncStatusBadge` + pull-to-refresh di `HomeScreen`, kartu `SINKRONISASI` & tombol salin kode pairing di `AccountScreen`; 9 test baru (`sync_engine_test.dart` & `sync_ui_test.dart`), `flutter analyze` bersih, `102/102` `flutter test` lulus, backend `typecheck` bersih & `30/30` Vitest lulus |
| 2027-01-02 | - | Fase 3.6 | Uji konkuren 2 perangkat Flutter (`test/multi_device_concurrency_test.dart`, `test/support/fake_cloud_sync_server.dart`) & backend D1 (`backend/test/concurrency.test.ts`): transaksi lintas perangkat tanpa duplikasi, penjualan offline simultan (`10 - 2 - 1 = 7`), edit harga offline + jual offline, kasbon/pelunasan & batal restock, produk bervarian, serta revoke perangkat; menemukan & memperbaiki 3 edge case nyata (tie-breaker urutan parent-child outbox, pengurangan delta pending pada `initialStock` di `SyncOutboxMapper`, dan menjaga `updatedAt` tidak ter-bump saat perubahan stok delta di `TransactionRepository`/`ProductRepository`); `flutter analyze` bersih, `107/107` `flutter test` lulus, backend `typecheck` bersih, `34/34` Vitest lulus & `wrangler deploy --dry-run` OK - **Fase 3 selesai 100%** |
| 2027-01-02 | - | Fase 4.1 | Ekspor data transaksi nyata (`lib/domain/transaction_export.dart`): workbook `.xlsx` via `excel` dengan sheet `Transaksi` + sheet opsional `Rincian Produk`, filter rentang tanggal inklusif, pengecualian transaksi `EXPENSE`, ringkasan jumlah transaksi/total di `ExportDataScreen`, tanggal awal/akhir dinamis, simpan sementara + bagikan via `share_plus` (`lib/data/export/transaction_export_handler.dart`), dan arsip opsional ke R2 lewat endpoint `POST /exports` + `CloudExportApi` (`lib/data/cloud/cloud_export_api.dart`, validasi MIME/header XLSX/maks. 10 MB, isolasi `store_id`); 7 test Flutter baru (`test/export_data_test.dart`) & 2 test backend baru (`media.test.ts`), `flutter analyze` bersih, `114/114` `flutter test` lulus, backend `typecheck` bersih & `36/36` Vitest lulus |
| 2027-01-02 | - | Fase 4.2 | Impor produk nyata (`lib/domain/product_import.dart`): template XLSX 4 sheet (`product`, `product_variant`, `product_wholesale`, `product_option`) + tombol `UNDUH CONTOH` via `share_plus` (`lib/data/import/product_import_handler.dart`), `CARI` via `file_picker` untuk `.xlsx` & `.csv` 12 kolom, parser/validator harga ribuan-koma & desimal, SKU kosong fallback `name`, `featured`/`unlimited` `yes`/`no`, kategori kosong → `Tanpa Kategori`, auto-create kategori/satuan, penolakan formula, preview baris valid/error di tab `PRODUK` + konfirmasi `LANJUT`, lalu batch upsert SQLite + relasi anak & `sync_outbox` (`ProductRepository.upsertBatch`, `EcoState.importProducts`); 10 test baru (`test/product_import_test.dart`), `flutter analyze` bersih, `124/124` `flutter test` lulus - **Fase 4 selesai 100%** |
| 2027-01-02 | - | Fase 5.1 | Kamera scanner barcode nyata (`mobile_scanner ^7.5.1` + izin `CAMERA` di `AndroidManifest.xml`): `BarcodeScanService` (`BarcodeMatcher` produk/varian/SKU/pelanggan, `SystemScanFeedbackPlayer` mengikuti `state.scanSound`, `CameraBarcodeScanHandler`), `BarcodeScannerScreen` (torch, switch camera, anti-duplikat, dialog `INPUT MANUAL`), wiring tombol `Pindai` di `AddTransactionScreen` (+ pencarian barcode/varian), `EditProductScreen`, & `AddCustomerScreen`; 6 test baru (`test/barcode_scanner_test.dart`), `flutter analyze` bersih & `130/130` `flutter test` lulus |
| 2027-01-02 | - | Fase 5.2 | Gambar produk & logo toko nyata (`image_picker`, `flutter_image_compress`): `CloudMediaApi` (`POST /media/upload`, `GET/DELETE /media/:key` R2), `MediaCacheStore` (LRU memori + berkas `<appDocs>/eco_media/`), `MediaService` (kompresi WebP Android/iOS + fallback PNG `dart:ui`, resize logo ≤ `300 x 150 px` & produk ≤ `800 x 800 px`, fallback offline `local_*` + auto-upload sebelum push di `SyncController`), hidrasi `app_settings` di `SyncOutboxMapper`, widget `EcoMediaImage` + sheet kamera/galeri/hapus, wiring di `EditProductScreen`, `ProductsScreen`, `AddTransactionScreen`, `ReceiptSettingsScreen` (`receiptStoreLogoKey` + preview tab `LIHAT CONTOH`), & `ReceiptDialog`; 6 test baru (`test/media_service_test.dart`), `flutter analyze` bersih & `136/136` `flutter test` lulus |
