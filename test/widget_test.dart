import 'package:eco_pos/main.dart';
import 'package:eco_pos/state.dart';
import 'package:eco_pos/widgets/common.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> _loadFonts() async {
  final loader = FontLoader('Roboto')
    ..addFont(rootBundle.load('assets/fonts/Roboto-Light.ttf'))
    ..addFont(rootBundle.load('assets/fonts/Roboto-Regular.ttf'))
    ..addFont(rootBundle.load('assets/fonts/Roboto-Medium.ttf'))
    ..addFont(rootBundle.load('assets/fonts/Roboto-Bold.ttf'))
    ..addFont(rootBundle.load('assets/fonts/Roboto-Black.ttf'));
  await loader.load();
}

Future<void> _pumpApp(WidgetTester tester) async {
  tester.view.physicalSize = const Size(360, 704);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(const EcoApp(showSplash: false));
  await tester.pumpAndSettle();
}

/// Lets floating snackbars time out so they no longer cover bottom controls.
Future<void> _dismissSnack(WidgetTester tester) async {
  await tester.pump(const Duration(seconds: 3));
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(_loadFonts);

  testWidgets('splash screen tampil lalu masuk ke beranda', (tester) async {
    tester.view.physicalSize = const Size(360, 704);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const EcoApp());
    await tester.pump(const Duration(milliseconds: 250));

    expect(find.text('Kasir Pintar & Praktis'), findsOneWidget);
    expect(find.text('v1.0.0'), findsOneWidget);

    await tester.pumpAndSettle();
    expect(find.text('Pesanan Baru'), findsOneWidget);
  });

  testWidgets('alur transaksi lengkap dari beranda sampai detail', (
    tester,
  ) async {
    await _pumpApp(tester);

    // Home
    expect(find.text('Pesanan Baru'), findsOneWidget);
    expect(find.text('KERANJANG AKTIF'), findsOneWidget);
    expect(find.text('Tidak ada keranjang yang aktif'), findsOneWidget);

    // Home -> Pesanan Baru
    await tester.tap(find.text('Pesanan Baru'));
    await tester.pumpAndSettle();
    expect(find.text('Tambah Transaksi'), findsOneWidget);

    // Add products: 2x 73.000 + 1x 27.000 = 173.000
    await tester.tap(find.text('1 Ds ABC Botol 200').first);
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.keyboard_arrow_up_rounded), findsNothing);
    await tester.tap(find.text('1 Ds ABC Botol 200').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('1 Ds Aqua vit 240 ml').first);
    await tester.pumpAndSettle();
    expect(find.text('Rp173.000'), findsOneWidget);

    // Swipe up to expand GPU-translated cart sheet and swipe down to collapse.
    final handleFinder = find.byKey(const ValueKey('cart-sheet-handle'));
    final collapsedTop = tester.getTopLeft(handleFinder).dy;
    await tester.drag(handleFinder, const Offset(0, -240));
    await tester.pumpAndSettle();
    final expandedTop = tester.getTopLeft(handleFinder).dy;
    expect(expandedTop, lessThan(collapsedTop));
    expect(find.text('Hapus semua'), findsOneWidget);
    expect(find.text('2 pcs'), findsOneWidget);
    expect(find.text('1 pcs'), findsOneWidget);
    await tester.drag(handleFinder, const Offset(0, 240));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(handleFinder).dy, closeTo(collapsedTop, 2));

    // Continue to checkout.
    await tester.tap(find.byKey(const ValueKey('cart-checkout-btn')));
    await tester.pumpAndSettle();
    expect(find.text('Rincian'), findsOneWidget);
    expect(find.text('Total Akhir'), findsOneWidget);
    expect(find.text('BAYAR LUNAS'), findsOneWidget);

    // Rincian tab: note, manual invoice.
    await tester.tap(find.text('RINCIAN'));
    await tester.pumpAndSettle();
    expect(find.text('Catatan (Opsional)'), findsOneWidget);
    await tester.enterText(
      find.byType(TextField).first,
      'Pesanan pelanggan setia',
    );
    await tester.tap(find.byType(EcoSwitch).at(1));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'IN/TEST/001');
    expect(find.text('Nomor Antrian'), findsOneWidget);

    // Pembayaran tab.
    await tester.tap(find.text('PEMBAYARAN'));
    await tester.pumpAndSettle();
    expect(find.text('Jenis Pembayaran'), findsOneWidget);
    expect(find.text('Total Dibayar'), findsOneWidget);

    // 50% menjadi pratinjau kasbon (Belum Lunas), lalu ganti ke 100% untuk lunas.
    await tester.tap(find.text('50%'));
    await tester.pumpAndSettle();
    expect(find.text('BAYAR SEBAGIAN'), findsOneWidget);
    expect(find.text('BELUM LUNAS'), findsOneWidget);
    expect(find.text('Sisa Tagihan'), findsOneWidget);

    // 100% then pay.
    await tester.tap(find.text('100%'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('BAYAR LUNAS'));
    await tester.pumpAndSettle();

    // Success screen.
    expect(find.text('TRANSAKSI'), findsOneWidget);
    expect(find.text('IN/TEST/001'), findsOneWidget);
    expect(find.text('LUNAS'), findsOneWidget);
    expect(find.text('SELESAI'), findsOneWidget);

    // Receipt dialog.
    await tester.tap(find.text('STRUK'));
    await tester.pumpAndSettle();
    expect(find.text('Struk Transaksi'), findsOneWidget);
    expect(find.text('Pesanan pelanggan setia'), findsOneWidget);
    await tester.tap(find.text('TUTUP'));
    await tester.pumpAndSettle();

    // Finish -> back to root, cart is cleared.
    await tester.tap(find.text('SELESAI'));
    await tester.pumpAndSettle();
    expect(find.text('Pesanan Baru'), findsOneWidget);
    expect(find.text('Tidak ada keranjang yang aktif'), findsOneWidget);

    // Hari Ini shows the new transaction.
    await tester.tap(find.byKey(const ValueKey('nav-today')));
    await tester.pumpAndSettle();
    expect(find.text('Transaksi & Pengeluaran'), findsOneWidget);
    expect(find.text('IN/TEST/001'), findsOneWidget);

    // Open detail.
    await tester.tap(find.text('IN/TEST/001'));
    await tester.pumpAndSettle();
    expect(find.text('Transaksi'), findsOneWidget);
    expect(find.text('Nomor Invoice'), findsOneWidget);
    expect(find.text('RINCIAN'), findsOneWidget);
    expect(find.text('PEMBAYARAN'), findsOneWidget);
    expect(find.text('PENDAPATAN'), findsOneWidget);
    expect(find.text('Laba'), findsOneWidget);

    // Edit note via the Catatan action.
    await tester.tap(find.byIcon(Icons.edit_rounded));
    await tester.pumpAndSettle();
    expect(find.text('Catatan Transaksi'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Sudah dihubungi');
    await tester.tap(find.text('Simpan'));
    await tester.pumpAndSettle();
    expect(find.text('Sudah dihubungi'), findsOneWidget);
    await _dismissSnack(tester);

    // Struk action.
    await tester.tap(find.byIcon(Icons.receipt_rounded).first);
    await tester.pumpAndSettle();
    expect(find.text('Struk Transaksi'), findsOneWidget);
    expect(find.text('Sudah dihubungi'), findsNWidgets(2));
    await tester.tap(find.text('TUTUP'));
    await tester.pumpAndSettle();

    // Cancel transaction.
    await tester.tap(find.byIcon(Icons.delete_forever_rounded));
    await tester.pumpAndSettle();
    expect(find.text('Batalkan Transaksi'), findsOneWidget);
    await tester.tap(find.text('Ya, Batalkan'));
    await tester.pumpAndSettle();
    expect(find.text('DIBATALKAN'), findsOneWidget);

    // Back to Hari Ini: cancelled transaction is hidden by default setting.
    await tester.tap(find.byIcon(Icons.arrow_back_rounded));
    await tester.pumpAndSettle();
    expect(find.text('Tidak ada transaksi'), findsOneWidget);
    expect(find.text('IN/TEST/001'), findsNothing);
  });

  testWidgets('menu lainnya membuka semua layar pendukung', (tester) async {
    await _pumpApp(tester);

    // More tab
    await tester.tap(find.byKey(const ValueKey('nav-more')));
    await tester.pumpAndSettle();
    for (final label in const [
      'Pengaturan',
      'Pelanggan',
      'Diskon',
      'Satuan',
      'Jenis Pembayaran',
      'Cadangkan',
      'Impor Produk',
      'Printer',
      'Kebijakan Privasi',
      'Hubungi Kami',
    ]) {
      expect(find.text(label), findsOneWidget, reason: 'tile $label');
    }
    expect(find.text('v1.0.0'), findsOneWidget);

    // Placeholder dialog.
    await tester.ensureVisible(find.text('Kebijakan Privasi'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Kebijakan Privasi'));
    await tester.pumpAndSettle();
    expect(find.textContaining('tidak dikirim ke server'), findsOneWidget);
    await tester.tap(find.text('Mengerti'));
    await tester.pumpAndSettle();

    // Hubungi Kami -> Pertanyaan Umum
    await tester.ensureVisible(find.text('Hubungi Kami'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Hubungi Kami'));
    await tester.pumpAndSettle();
    expect(find.text('Pertanyaan Umum'), findsOneWidget);
    expect(find.text('Apakah Eco POS akan selalu gratis?'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.arrow_back_rounded));
    await tester.pumpAndSettle();

    // Scroll back up to top of MoreScreen for remaining tiles.
    await tester.ensureVisible(find.text('Pengaturan'));
    await tester.pumpAndSettle();

    // Pelanggan -> Tambah Pelanggan & Impor Kontak
    await tester.tap(find.text('Pelanggan'));
    await tester.pumpAndSettle();
    expect(find.text('Belum ada pelanggan'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.menu_book_rounded));
    await tester.pumpAndSettle();
    expect(find.text('Impor Kontak'), findsOneWidget);
    expect(find.text('Mahruz'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.close_rounded));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.add_rounded));
    await tester.pumpAndSettle();
    expect(find.text('Tambah Pelanggan'), findsOneWidget);
    expect(find.text('Barcode (Opsional)'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.close_rounded));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.arrow_back_rounded));
    await tester.pumpAndSettle();

    // Diskon -> Tambah Diskon
    await tester.tap(find.text('Diskon'));
    await tester.pumpAndSettle();
    expect(find.text('Tidak ada diskon'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.add_rounded));
    await tester.pumpAndSettle();
    expect(find.text('Tambah Diskon'), findsOneWidget);
    expect(find.text('Kode Promo (Opsional)'), findsOneWidget);
    await tester.enterText(find.byType(TextField).first, 'Promo Akhir Tahun');
    await tester.pumpAndSettle();
    await tester.tap(find.text('LANJUT'));
    await tester.pumpAndSettle();
    expect(find.text('Dengan Produk'), findsOneWidget);
    await tester.tap(find.text('SIMPAN'));
    await tester.pumpAndSettle();
    expect(find.text('Promo Akhir Tahun'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.arrow_back_rounded));
    await tester.pumpAndSettle();
    await _dismissSnack(tester);

    // Jenis Pembayaran
    await tester.tap(find.text('Jenis Pembayaran'));
    await tester.pumpAndSettle();
    expect(find.text('Cash'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.add_rounded));
    await tester.pumpAndSettle();
    expect(find.text('Tambah Jenis Pembayaran'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'OVO');
    await tester.tap(find.text('TAMBAH'));
    await tester.pumpAndSettle();
    expect(find.text('OVO'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.arrow_back_rounded));
    await tester.pumpAndSettle();
    await _dismissSnack(tester);

    // Pengaturan
    await tester.tap(find.text('Pengaturan'));
    await tester.pumpAndSettle();
    expect(find.text('UMUM'), findsOneWidget);
    expect(find.text('KERANJANG'), findsOneWidget);
    expect(find.text('TRANSAKSI'), findsOneWidget);
    expect(find.text('Produk baru di atas'), findsOneWidget);
    expect(
      find.text('Pembatalan transaksi mengisi kembali stok'),
      findsOneWidget,
    );
    expect(find.text('MATI'), findsOneWidget);

    // Mata Uang searchable sheet
    await tester.tap(find.text('Mata Uang'));
    await tester.pumpAndSettle();
    expect(find.text('USD'), findsOneWidget);
    expect(find.text('United States Dollar'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'IDR');
    await tester.pumpAndSettle();
    expect(find.text('Indonesia Rupiah'), findsOneWidget);
    await tester.tap(find.text('Indonesia Rupiah'));
    await tester.pumpAndSettle();

    // Tema dialog
    await tester.tap(find.text('Tema'));
    await tester.pumpAndSettle();
    expect(find.text('Terang'), findsOneWidget);
    expect(find.text('Gelap'), findsOneWidget);
    await tester.tap(find.text('Sistem').last);
    await tester.pumpAndSettle();

    // Urutkan dialog
    await tester.tap(find.text('Urutkan'));
    await tester.pumpAndSettle();
    expect(find.text('Produk baru di bawah'), findsOneWidget);
    expect(find.text('Nama Z-A'), findsOneWidget);
    expect(find.text('Harga terkecil'), findsOneWidget);
    expect(find.text('Harga termahal'), findsOneWidget);
    await tester.tap(find.text('Harga termahal'));
    await tester.pumpAndSettle();
    expect(find.text('Harga termahal'), findsOneWidget);
    await tester.tap(find.text('Urutkan'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Produk baru di atas'));
    await tester.pumpAndSettle();

    // Struk 4-tab screen
    await tester.tap(find.text('Struk'));
    await tester.pumpAndSettle();
    expect(find.text('UMUM'), findsOneWidget);
    expect(find.text('Ukuran Teks'), findsOneWidget);
    await tester.tap(find.text('LANJUT'));
    await tester.pumpAndSettle();
    expect(find.text('Logo Toko'), findsOneWidget);
    await tester.tap(find.text('LANJUT'));
    await tester.pumpAndSettle();
    expect(find.text('Catatan Kaki'), findsOneWidget);
    await tester.tap(find.text('LANJUT'));
    await tester.pumpAndSettle();
    expect(find.text('KENTANG GORENG'), findsOneWidget);
    expect(find.text('Rp3.932,50'), findsNWidgets(2));
    expect(find.text('SIMPAN'), findsOneWidget);
    await tester.tap(find.text('SIMPAN'));
    await tester.pumpAndSettle();
    await _dismissSnack(tester);

    // Perhitungan Biaya
    await tester.tap(find.text('Perhitungan Biaya'));
    await tester.pumpAndSettle();
    expect(find.text('PENGIRIMAN'), findsOneWidget);
    expect(find.text('LAYANAN'), findsOneWidget);
    expect(find.text('PAJAK'), findsOneWidget);
    expect(find.text('5%'), findsOneWidget);
    expect(find.text('10%'), findsOneWidget);
    expect(find.text('Inklusif'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.arrow_back_rounded));
    await tester.pumpAndSettle();

    // Nomor Antrian
    await tester.tap(find.text('Nomor Antrian'));
    await tester.pumpAndSettle();
    expect(find.text('Aktifkan nomor antrian'), findsOneWidget);
    expect(find.text('Jadwal Atur Ulang'), findsOneWidget);
    expect(find.text('05.00'), findsOneWidget);
    await tester.tap(find.byType(EcoSwitch));
    await tester.pumpAndSettle();
    await tester.tap(find.text('SIMPAN'));
    await tester.pumpAndSettle();
    expect(find.text('AKTIF'), findsOneWidget);
    await _dismissSnack(tester);

    // Nomor Invoice
    await tester.tap(find.text('Nomor Invoice'));
    await tester.pumpAndSettle();
    expect(find.text('Bawaan'), findsOneWidget);
    expect(find.text('EX/20201231/ABC-DEF'), findsOneWidget);
    expect(find.text('IN/20201231/ABC-DEF'), findsOneWidget);
    await tester.tap(find.text('SIMPAN'));
    await tester.pumpAndSettle();
    await _dismissSnack(tester);

    await tester.tap(find.byType(EcoSwitch).first);
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.arrow_back_rounded));
    await tester.pumpAndSettle();

    // Satuan
    await tester.tap(find.text('Satuan'));
    await tester.pumpAndSettle();
    expect(find.text('pcs'), findsOneWidget);
    expect(find.text('dus'), findsOneWidget);
    expect(find.text('Nilai bulat'), findsWidgets);
    await tester.drag(find.byType(ListView).first, const Offset(0, -160));
    await tester.pumpAndSettle();
    expect(find.text('gal'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.add_rounded));
    await tester.pumpAndSettle();
    expect(find.text('Tambah Satuan'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(Dialog),
        matching: find.text('Pecahan'),
      ),
      findsOneWidget,
    );
    await tester.enterText(find.byType(TextField), 'liter');
    await tester.tap(find.text('TAMBAH'));
    await tester.pumpAndSettle();
    await tester.drag(find.byType(ListView).first, const Offset(0, -160));
    await tester.pumpAndSettle();
    expect(find.text('liter'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.arrow_back_rounded));
    await tester.pumpAndSettle();

    // Impor Produk
    await tester.tap(find.text('Impor Produk'));
    await tester.pumpAndSettle();
    expect(find.text('UNDUH CONTOH'), findsOneWidget);
    expect(find.text('Tidak ada'), findsOneWidget);
    await tester.tap(find.text('CARI'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('contoh_produk.xlsx'));
    await tester.pumpAndSettle();
    expect(find.text('contoh_produk.xlsx'), findsOneWidget);
    await tester.tap(find.text('LANJUT'));
    await tester.pumpAndSettle();
    expect(find.text('Impor Produk'), findsWidgets);
    await tester.tap(find.text('Impor'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Impor selesai'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.arrow_back_rounded));
    await tester.pumpAndSettle();
    await _dismissSnack(tester);

    // Printer
    await tester.tap(find.text('Printer'));
    await tester.pumpAndSettle();
    expect(find.text('RPP02N'), findsWidgets);
    expect(find.text('ici'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.add_rounded));
    await tester.pumpAndSettle();
    expect(find.text('Tambah Printer'), findsOneWidget);
    await tester.tap(find.text('CARI PRINTER'));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.arrow_back_rounded));
    await tester.pumpAndSettle();
    await _dismissSnack(tester);

    // Cadangkan
    await tester.tap(find.text('Cadangkan'));
    await tester.pumpAndSettle();
    expect(find.text('PENCADANGAN'), findsOneWidget);
    expect(find.text('SELESAI'), findsOneWidget);
    expect(find.text('CARA KERJA'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.cancel_rounded));
    await tester.pumpAndSettle();
    expect(find.text('Matikan Pencadangan'), findsOneWidget);
    await tester.tap(find.text('Matikan').last);
    await tester.pumpAndSettle();
    expect(find.text('MATI'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.arrow_back_rounded));
    await tester.pumpAndSettle();
  });

  testWidgets('tab laporan, produk, kategori, ekspor dan saring berfungsi', (
    tester,
  ) async {
    await _pumpApp(tester);

    // Produk tab: search and open Ubah Produk.
    await tester.tap(find.byKey(const ValueKey('nav-products')));
    await tester.pumpAndSettle();
    expect(find.text('Produk (10)'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Indomie');
    await tester.pumpAndSettle();
    expect(find.text('1 Ds Indomie Goreng'), findsOneWidget);
    expect(find.text('1 Ds ABC Botol 200'), findsNothing);
    await tester.tap(find.text('1 Ds Indomie Goreng'));
    await tester.pumpAndSettle();
    expect(find.text('Ubah Produk'), findsOneWidget);
    expect(find.text('INFO'), findsOneWidget);
    expect(find.text('HARGA'), findsOneWidget);
    expect(find.text('PILIHAN'), findsOneWidget);
    expect(find.text('LANJUT'), findsOneWidget);

    // Step through INFO -> HARGA -> PILIHAN -> SIMPAN.
    await tester.tap(find.text('LANJUT'));
    await tester.pumpAndSettle();
    expect(find.text('Harga Jual'), findsOneWidget);
    expect(find.text('Satuan'), findsOneWidget);
    await tester.tap(find.text('LANJUT'));
    await tester.pumpAndSettle();
    expect(find.text('Pilihan Baru'), findsOneWidget);
    expect(find.text('Penggunaan Pilihan'), findsOneWidget);
    expect(find.text('SIMPAN'), findsOneWidget);
    await tester.tap(find.text('SIMPAN'));
    await tester.pumpAndSettle();
    expect(find.text('Produk (10)'), findsOneWidget);
    await _dismissSnack(tester);

    // Clear search and test Mode Stok toggle.
    await tester.enterText(find.byType(TextField), '');
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.unarchive_rounded));
    await tester.pumpAndSettle();
    expect(find.text('Produk - Mode Stok'), findsOneWidget);
    expect(find.text('Meris Xl Isi 8'), findsOneWidget);
    expect(find.text('-1 pcs'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.unarchive_rounded));
    await tester.pumpAndSettle();
    expect(find.text('Produk (10)'), findsOneWidget);

    // Test Kategori screen.
    await tester.tap(find.byIcon(Icons.category_rounded));
    await tester.pumpAndSettle();
    expect(find.text('Kategori'), findsOneWidget);
    expect(find.text('Geligab60 Ml'), findsOneWidget);
    await tester.drag(find.byType(ReorderableListView), const Offset(0, -400));
    await tester.pumpAndSettle();
    expect(find.text('Batangan/Satuan'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.arrow_back_rounded));
    await tester.pumpAndSettle();

    // Hari Ini: Ekspor Data & Saring screens.
    await tester.tap(find.byKey(const ValueKey('nav-today')));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.download_rounded));
    await tester.pumpAndSettle();
    expect(find.text('Ekspor Data'), findsOneWidget);
    expect(find.text('Tanggal Awal'), findsOneWidget);
    expect(find.text('EKSPOR DATA'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.arrow_back_rounded));
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.tune_rounded));
    await tester.pumpAndSettle();
    expect(find.text('Saring'), findsOneWidget);
    expect(find.text('Hari Ini'), findsOneWidget);
    expect(find.text('Atur Rentang'), findsOneWidget);
    expect(find.text('Pembayaran'), findsOneWidget);
    expect(find.text('Tipe'), findsOneWidget);
    await tester.tap(find.text('Bulan Ini'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('TERAPKAN'));
    await tester.pumpAndSettle();
    expect(find.text('Bulan Ini'), findsOneWidget);

    // Laporan tab.
    await tester.tap(find.byKey(const ValueKey('nav-report')));
    await tester.pumpAndSettle();
    expect(find.text('Minggu Lalu'), findsOneWidget);
    expect(find.text('PRODUK TERLAKU'), findsOneWidget);
    expect(find.text('KATEGORI TERLAKU'), findsOneWidget);
    expect(find.text('Tidak Ada Data'), findsWidgets);
  });

  testWidgets('keranjang swipe ringan tampil kartu hijau dan bisa ubah qty',
      (tester) async {
    tester.view.physicalSize = const Size(360, 704);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final state = EcoState();
    addTearDown(state.dispose);

    await tester.pumpWidget(EcoApp(state: state, showSplash: false));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Pesanan Baru'));
    await tester.pumpAndSettle();

    final productsToAdd = [
      state.products[0].name,
      state.products[1].name,
      state.products[2].name,
      state.products[3].name,
    ];
    for (final name in productsToAdd) {
      await tester.tap(find.text(name).first);
      await tester.pumpAndSettle();
    }

    final handleFinder = find.byKey(const ValueKey('cart-sheet-handle'));
    final sheetFinder = find.byKey(const ValueKey('cart-swipe-sheet'));
    expect(find.byIcon(Icons.keyboard_arrow_up_rounded), findsNothing);
    final collapsedTop = tester.getTopLeft(handleFinder).dy;

    // Swipe up handle to reveal all 4 pale-green cart cards.
    await tester.drag(handleFinder, const Offset(0, -240));
    await tester.pumpAndSettle();
    final expandedTop = tester.getTopLeft(handleFinder).dy;
    expect(expandedTop, lessThan(collapsedTop));
    for (final name in productsToAdd) {
      expect(
        find.descendant(of: sheetFinder, matching: find.text(name)),
        findsOneWidget,
      );
    }
    expect(
      find.descendant(of: sheetFinder, matching: find.text('1 pcs')),
      findsNWidgets(4),
    );

    // Tap first card to open qty sheet, increment to 2, and save.
    await tester.tap(
      find.descendant(of: sheetFinder, matching: find.text(productsToAdd[0])),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.add_rounded));
    await tester.pumpAndSettle();
    await tester.tap(find.text('SIMPAN'));
    await tester.pumpAndSettle();
    expect(
      find.descendant(of: sheetFinder, matching: find.text('2 pcs')),
      findsOneWidget,
    );

    // Swipe down on handle to collapse back to original position.
    await tester.drag(handleFinder, const Offset(0, 240));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(handleFinder).dy, closeTo(collapsedTop, 2));
  });
}
