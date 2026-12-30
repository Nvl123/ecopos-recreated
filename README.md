# ECO POS — Rekreasi Aplikasi Kasir (Flutter)

Rekreasi antarmuka dan pengembangan bertahap aplikasi kasir Android **ECO POS** menggunakan Flutter.

> **Status Proyek:** **Fase 0 (Seluruh UI — 30 layar)** sudah selesai dan terverifikasi.  
> Roadmap backend terpusat (**Cloudflare Workers + D1 + R2** & **Offline-First SQLite**), strategi sinkronisasi multi-perangkat, serta checklist progress dicatat di **[PLAYBOOK.md](PLAYBOOK.md)**.

## Menjalankan

```bash
copy .env.example .env     # siapkan environment lokal (tidak ikut ter-commit)
flutter pub get
flutter run -d chrome      # pratinjau di browser
flutter devices            # cek ID perangkat Android yang terhubung
flutter run -d <device_id> # jalankan di HP Android (debug + hot reload)
flutter analyze            # analisis statis (harus 0 issue)
flutter test               # jalankan semua widget test
flutter build apk --release
```

> File `.env` otomatis diabaikan oleh `.gitignore` (termasuk `.dev.vars` untuk Cloudflare Wrangler). Gunakan `.env.example` sebagai template variabel yang aman untuk di-commit.

Target tata letak: lebar logis **360–390 dp**. Di Chrome desktop, gunakan mode perangkat/responsif dengan lebar tersebut agar proporsi mendekati tampilan HP.

## Layar yang Tersedia (Fase 0 — Selesai)

| Area | Layar |
| --- | --- |
| **Tab Utama** | **Beranda** (Pengeluaran/Pendapatan, Pesanan Baru, Keranjang Aktif), **Produk** (cari, Mode Stok, Kategori, edit/tambah), **Hari Ini** (riwayat per tanggal, Ekspor Data, Saring), **Laporan** (ringkasan periode, produk & kategori terlaris), **Menu** (grid 10 fitur). |
| **Transaksi** | **Tambah Transaksi** (filter kategori, keranjang bottom sheet), **Rincian / Checkout** (tab `PRODUK`, `RINCIAN`, `PEMBAYARAN`), **Pembayaran Sukses**, dialog **Struk**, **Detail Transaksi** (`INFO`, `PRODUK`, `RIWAYAT`, Batal/Pesan Ulang/Catatan/Struk). |
| **Produk & Riwayat** | **Ubah / Tambah Produk** (`INFO`, `HARGA`, `PILIHAN`), **Mode Stok**, **Kategori** (drag-and-drop & warna), **Ekspor Data**, **Saring** (grid periode 4×2, rentang custom, filter pembayaran & tipe). |
| **Pengaturan** | Halaman **Pengaturan** (`UMUM`, `KERANJANG`, `TRANSAKSI`), **Mata Uang** (searchable sheet), **Tema** (dialog), **Urutkan** (6 opsi dialog), **Struk** (4 tab + `LIHAT CONTOH`), **Perhitungan Biaya**, **Nomor Antrian**, **Nomor Invoice**. |
| **Menu Pendukung** | **Pelanggan**, **Tambah / Ubah Pelanggan**, **Impor Kontak**, **Diskon**, **Tambah / Ubah Diskon** (`INFO`, `PRODUK`), **Satuan** (dialog Pecahan), **Jenis Pembayaran** (sinkron ke Checkout), **Cadangkan**, **Impor Produk**, **Printer**, **Pertanyaan Umum (FAQ)**. |

## Catatan Implementasi Saat Ini

- **Hanya Flutter SDK + Material Icons** (tanpa paket pihak ketiga untuk menjaga Fase 0 ringan). Font **Roboto** dibundel di `assets/fonts/` (weight 300/400/500/700/900).
- Ilustrasi logo **ECO POS**, empty state transaksi, dan logo **Google Drive** digambar dengan `CustomPainter` di `lib/widgets/artwork.dart`.
- **State masih di memori** melalui `EcoState` (`ChangeNotifier`) + `EcoScope` (`InheritedNotifier`) sebagai fondasi sebelum masuk ke **Fase 1 (SQLite lokal)** dan **Fase 3 (Cloudflare Workers + D1 + R2)**.
- Tindakan seperti cetak Bluetooth, scan barcode kamera, impor/ekspor Excel nyata, dan backup cloud akan diimplementasikan bertahap sesuai **[PLAYBOOK.md](PLAYBOOK.md)**.

## Rencana Backend & Multi-Perangkat

Lihat **[PLAYBOOK.md](PLAYBOOK.md)** untuk detail lengkap dan checkpoint:
- **Fase 1**: Database Lokal SQLite (`drift`) & Repository Layer (Offline-First).
- **Fase 2**: Logika Bisnis Kasir (diskon, pengiriman, layanan, pajak, laba, buku besar stok, belum lunas, invoice/antrian).
- **Fase 3**: Backend Pusat **Cloudflare Workers + D1 + R2 (10 GB free)** & Sync Multi-Perangkat.
- **Fase 4**: Impor & Ekspor Excel (`.xlsx`).
- **Fase 5**: Scanner Barcode, Gambar Produk/Logo ke R2, Impor Kontak HP, Printer Thermal Bluetooth ESC/POS.
- **Fase 6**: Backup/Restore R2, Tema Dinamis & Rilis Produksi.

## Struktur Folder `lib/`

```text
lib/
  main.dart                       # EcoApp, EcoScope, MaterialApp
  theme.dart                      # palet warna, teks Roboto, ThemeData
  models.dart                     # Product, CategoryItem, Customer, DiscountItem, CartItem, TransactionRecord
  state.dart                      # EcoState + EcoScope
  utils/format.dart               # format Rupiah, tanggal, waktu
  widgets/
    artwork.dart                  # EcoLogo, TransactionEmptyIllustration, GoogleDriveLogo
    common.dart                   # EcoScaffold, EcoAppBar, EcoPillButton, EcoSwitch, EcoTabBar, dll.
    receipt_dialog.dart           # dialog struk transaksi
  screens/
    root_shell.dart               # bottom navigation 5 tab
    home_screen.dart              # Beranda
    products_screen.dart          # Produk & Mode Stok
    edit_product_screen.dart      # Ubah / Tambah Produk (3 tab)
    categories_screen.dart        # Kategori (reorderable)
    today_screen.dart             # Hari Ini (Riwayat Transaksi)
    export_data_screen.dart       # Ekspor Data
    transaction_filter_screen.dart# Saring Transaksi
    report_screen.dart            # Laporan
    more_screen.dart              # Menu (10 fitur)
    add_transaction_screen.dart   # Tambah Transaksi
    checkout_screen.dart          # Rincian / Pembayaran
    success_screen.dart           # Pembayaran Sukses
    transaction_detail_screen.dart# Detail Transaksi
    settings_screen.dart          # Pengaturan (+ Mata Uang, Tema, Urutkan)
    receipt_settings_screen.dart  # Pengaturan Struk (4 tab)
    fee_calculation_screen.dart   # Perhitungan Biaya
    queue_number_screen.dart      # Nomor Antrian
    invoice_number_screen.dart    # Nomor Invoice
    customers_screen.dart         # Pelanggan
    add_customer_screen.dart      # Tambah / Ubah Pelanggan
    import_contacts_screen.dart   # Impor Kontak
    discounts_screen.dart         # Diskon
    add_discount_screen.dart      # Tambah / Ubah Diskon
    units_screen.dart             # Satuan
    payment_methods_screen.dart   # Jenis Pembayaran
    backup_screen.dart            # Cadangkan
    import_screen.dart            # Impor Produk
    printer_screen.dart           # Printer
    faq_screen.dart               # Pertanyaan Umum
test/
  widget_test.dart                # 3 widget test alur utama & seluruh layar
```
