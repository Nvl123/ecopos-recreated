# ECO POS — Rekreasi UI (Flutter)

Rekreasi antarmuka aplikasi kasir Android **ECO POS** berdasarkan 17 tangkapan layar referensi di folder ini. Proyek ini fokus pada **tampilan dan alur navigasi lokal**; backend, database, pencetakan nyata, impor Excel nyata, dan integrasi Google Drive sengaja tidak diimplementasikan.

## Menjalankan

```bash
flutter pub get
flutter run -d chrome      # atau: flutter run (emulator/perangkat Android)
flutter test               # 3 widget test alur utama
flutter build web          # build produksi web
```

Target tata letak: lebar logis **360–390 dp**. Di Chrome desktop, gunakan mode perangkat/responsif dengan lebar tersebut agar proporsi mendekati referensi.

## Layar yang tersedia

| Layar | Keterangan |
| --- | --- |
| **Beranda** | Logo ECO POS, tombol Pengeluaran/Pendapatan, kartu Pesanan Baru, bagian Keranjang Aktif (kosong/terisi). |
| **Produk** | Pencarian nama/SKU, daftar produk, ketuk baris untuk menambah ke keranjang, FAB membuka Tambah Transaksi. |
| **Hari Ini** | Pencarian transaksi, urutkan (Terbaru/Terlama/Nominal Terbesar), unduh laporan (dialog), kartu transaksi, empty state ilustrasi. |
| **Laporan** | Ringkasan periode (default Minggu Lalu, dapat diganti), kartu total, produk & kategori terlaris. |
| **Menu** | Grid 10 menu: Pengaturan, Pelanggan, Diskon, Satuan, Jenis Pembayaran, Cadangkan, Impor Produk, Printer, Kebijakan Privasi, Hubungi Kami. |
| **Tambah Transaksi** | Filter kategori, pencarian produk, badge jumlah di keranjang, bottom sheet KERANJANG dengan stepper ±, tombol total hijau menuju Rincian. |
| **Rincian (Checkout)** | Tab PRODUK (kartu item beige, subtotal, total akhir, 4 aksi), RINCIAN (catatan, opsi cetak catatan, pelanggan, invoice manual, nomor antrian), PEMBAYARAN (ringkasan, jenis pembayaran, total dibayar, tombol 0/25/50/100%). |
| **Pembayaran Sukses** | Invoice, status LUNAS, ringkasan Total/Pembayaran/Kembali, tombol STRUK (dialog struk) dan SELESAI. |
| **Detail Transaksi** | Tab INFO (invoice, catatan, RINCIAN, PEMBAYARAN, PENDAPATAN, aksi Batal/Pesan Ulang/Catatan/Struk), PRODUK, RIWAYAT. |
| **Pengaturan** | Bagian UMUM, KERANJANG, TRANSAKSI dengan switch dan pemilih (mata uang, tema, urutan produk, nomor antrian, dll.). |
| **Satuan** | Daftar satuan + FAB tambah satuan (lokal). |
| **Printer** | Daftar printer Bluetooth contoh + FAB dialog Tambah Printer. |
| **Impor Produk** | Tab DATA (info card, pilih berkas simulasi, TIPS) dan PRODUK (pratinjau hasil impor), tombol LANJUT aktif setelah berkas dipilih. |
| **Cadangkan** | Kartu status Google Drive, penjelasan CARA KERJA, aksi Matikan / Cadangkan Sekarang / Pulihkan. |

## Alur utama yang bisa dicoba

1. **Beranda → Pesanan Baru** (atau FAB di tab Produk).
2. Ketuk produk untuk menambah/menambah jumlah; ketuk **KERANJANG** untuk mengubah jumlah atau menghapus semua.
3. Ketuk tombol total hijau → layar **Rincian**.
4. Isi catatan / pelanggan / invoice manual di tab **RINCIAN** bila perlu.
5. Di tab **PEMBAYARAN**, pilih metode dan persentase bayar. Jika total dibayar kurang, aplikasi memberi snackbar dan tetap di layar.
6. Tekan **BAYAR LUNAS** → layar sukses → **SELESAI**.
7. Transaksi muncul di tab **Hari Ini**; ketuk kartu untuk membuka **Detail Transaksi**.
8. Di detail: **Batal** (dengan konfirmasi), **Pesan Ulang** (mengisi keranjang lalu membuka Tambah Transaksi), **Catatan** (dialog edit), **Struk** (dialog struk).
9. Transaksi yang dibatalkan disembunyikan dari Hari Ini selama pengaturan *Sembunyikan transaksi yang batal* aktif (bisa diubah di Menu → Pengaturan).

## Catatan implementasi

- **Hanya Flutter SDK + Material Icons** (tanpa paket pihak ketiga). Font Roboto dibundel di `assets/fonts/` (weight 300/400/500/700/900) agar tampilan konsisten di web dan Android.
- Logo ECO POS, ilustrasi empty state transaksi, dan logo Google Drive digambar dengan `CustomPainter` di `lib/widgets/artwork.dart`; ikon lain memakai Material Icons.
- **State hanya di memori** melalui `EcoState` (`ChangeNotifier`) + `EcoScope` (`InheritedNotifier`). Menutup aplikasi akan mereset data ke contoh awal.
- Semua data (8 produk contoh, transaksi, pengaturan) bersifat demo. Tindakan seperti impor, cadangan/pemulihan, printer, dan unduh laporan hanya berupa simulasi lokal (snackbar/dialog/perubahan state).
- Tema warna, ukuran huruf, dan jarak diambil dari pengukuran tangkapan layar referensi dan dikumpulkan di `lib/theme.dart` dan `lib/widgets/common.dart`.

## Struktur singkat

```
lib/
  main.dart                 # EcoApp, EcoScope, MaterialApp
  theme.dart                # palet warna, teks Roboto, ThemeData
  models.dart               # Product, CartItem, TransactionRecord
  state.dart                # EcoState + EcoScope (keranjang, transaksi, pengaturan)
  utils/format.dart         # format Rupiah, tanggal, waktu
  widgets/
    artwork.dart            # EcoLogo, TransactionEmptyIllustration, GoogleDriveLogo
    common.dart             # EcoScaffold, EcoAppBar, EcoPillButton, EcoSwitch, tab, dll.
    receipt_dialog.dart     # dialog struk
  screens/
    root_shell.dart         # bottom navigation 5 tab
    home_screen.dart        # Beranda
    products_screen.dart    # Produk
    today_screen.dart       # Hari Ini
    report_screen.dart      # Laporan
    more_screen.dart        # Menu
    add_transaction_screen.dart
    checkout_screen.dart    # Rincian / Pembayaran
    success_screen.dart
    transaction_detail_screen.dart
    settings_screen.dart
    units_screen.dart
    printer_screen.dart
    import_screen.dart
    backup_screen.dart
test/
  widget_test.dart          # tes alur transaksi, menu, dan tab
```
