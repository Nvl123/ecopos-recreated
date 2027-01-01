import 'package:drift/native.dart';
import 'package:eco_pos/data/local/app_database.dart';
import 'package:eco_pos/data/repositories/repositories.dart';
import 'package:eco_pos/main.dart';
import 'package:eco_pos/models.dart';
import 'package:eco_pos/state.dart';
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

const _kasbonProduct = Product(
  id: 'p-kasbon',
  name: 'Produk Kasbon',
  sku: 'KSB1',
  category: 'Makanan',
  price: 100000,
  costPrice: 60000,
  stock: 10,
  trackStock: true,
);

void main() {
  setUpAll(_loadFonts);

  test('DP, cicilan, dan pelunasan tersimpan di transaction_payments', () async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    final repos = EcoRepositories(db);
    addTearDown(db.close);

    final state1 = EcoState(repositories: repos);
    addTearDown(state1.dispose);
    await state1.initialize();

    state1.addProduct(_kasbonProduct);
    state1.addToCart(_kasbonProduct);
    final trx = state1.addTransaction(
      paid: 40000,
      method: 'Cash',
      note: 'Kasbon pelanggan',
      printNote: true,
      customer: 'Bu Ani',
      createdAt: DateTime(2026, 12, 30, 9, 30),
    );
    expect(trx.total, 100000);
    expect(trx.status, 'BELUM LUNAS');
    expect(trx.isUnpaid, isTrue);
    expect(trx.remaining, 60000);
    expect(state1.paymentsFor(trx.id), hasLength(1));
    expect(state1.paymentsFor(trx.id).single.amount, 40000);
    expect(state1.paymentsFor(trx.id).single.note, 'Pembayaran awal');
    await state1.flushPendingWrites();

    // Restart 1: transaksi Belum Lunas + pembayaran awal terbaca dari SQLite.
    final state2 = EcoState(repositories: repos);
    addTearDown(state2.dispose);
    await state2.initialize();
    final loaded = state2.transactionById(trx.id)!;
    expect(loaded.status, 'BELUM LUNAS');
    expect(loaded.paid, 40000);
    expect(loaded.remaining, 60000);
    expect(state2.paymentsFor(trx.id), hasLength(1));
    expect(state2.paymentsFor(trx.id).single.amount, 40000);

    // Cicilan pertama: masih Belum Lunas.
    final cicilan = state2.addTransactionPayment(
      trx.id,
      amount: 25000,
      method: 'QRIS',
      note: 'Cicilan pertama',
    );
    expect(cicilan, isNotNull);
    expect(loaded.paid, 65000);
    expect(loaded.status, 'BELUM LUNAS');
    expect(loaded.remaining, 35000);
    expect(state2.paymentsFor(trx.id), hasLength(2));
    await state2.flushPendingWrites();

    // Pelunasan penuh: status menjadi LUNAS.
    final pelunasan = state2.addTransactionPayment(
      trx.id,
      amount: 35000,
      method: 'Cash',
      note: 'Pelunasan',
    );
    expect(pelunasan, isNotNull);
    expect(loaded.paid, 100000);
    expect(loaded.status, 'LUNAS');
    expect(loaded.isPaidOff, isTrue);
    expect(loaded.remaining, 0);
    expect(state2.paymentsFor(trx.id), hasLength(3));

    // Pembayaran tambahan setelah LUNAS diabaikan.
    expect(
      state2.addTransactionPayment(
        trx.id,
        amount: 10000,
        method: 'Cash',
      ),
      isNull,
    );
    expect(state2.paymentsFor(trx.id), hasLength(3));
    await state2.flushPendingWrites();

    // Restart 2: riwayat lengkap & status LUNAS bertahan.
    final state3 = EcoState(repositories: repos);
    addTearDown(state3.dispose);
    await state3.initialize();
    final loaded3 = state3.transactionById(trx.id)!;
    expect(loaded3.status, 'LUNAS');
    expect(loaded3.paid, 100000);
    final payments = state3.paymentsFor(trx.id);
    expect(payments, hasLength(3));
    expect(payments.map((p) => p.amount), [40000, 25000, 35000]);
    expect(payments[1].method, 'QRIS');
    expect(payments[1].note, 'Cicilan pertama');
    expect(payments[2].note, 'Pelunasan');
    expect((await repos.transactions.getPayments(trx.id)).length, 3);
  });

  testWidgets('checkout DP dan pelunasan tampil di tab RIWAYAT Detail Transaksi',
      (tester) async {
    tester.view.physicalSize = const Size(360, 704);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final state = EcoState();
    addTearDown(state.dispose);
    state.addProduct(_kasbonProduct);

    await tester.pumpWidget(EcoApp(state: state, showSplash: false));
    await tester.pumpAndSettle();

    // Beranda -> Pesanan Baru -> Produk Kasbon -> Checkout.
    await tester.tap(find.text('Pesanan Baru'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Produk Kasbon'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Rp100.000').last);
    await tester.pumpAndSettle();

    // Bayar DP 50% -> transaksi Belum Lunas.
    await tester.tap(find.text('PEMBAYARAN'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('50%'));
    await tester.pumpAndSettle();
    expect(find.text('Sisa Tagihan'), findsOneWidget);
    expect(find.text('Rp50.000'), findsWidgets);
    expect(find.text('BELUM LUNAS'), findsOneWidget);
    await tester.tap(find.text('BAYAR SEBAGIAN'));
    await tester.pumpAndSettle();

    // Layar sukses menampilkan status Belum Lunas dan sisa tagihan.
    expect(find.text('BELUM LUNAS'), findsOneWidget);
    expect(find.text('Sisa'), findsOneWidget);
    expect(find.text('Rp50.000'), findsWidgets);
    await tester.tap(find.text('SELESAI'));
    await tester.pumpAndSettle();

    final trx = state.transactions.single;
    expect(trx.status, 'BELUM LUNAS');
    expect(trx.paid, 50000);
    expect(trx.remaining, 50000);

    // Buka Detail Transaksi dari tab Hari Ini.
    await tester.tap(find.byKey(const ValueKey('nav-today')));
    await tester.pumpAndSettle();
    expect(find.text('BELUM LUNAS'), findsOneWidget);
    await tester.tap(find.text(trx.invoice));
    await tester.pumpAndSettle();

    expect(find.text('BELUM LUNAS'), findsOneWidget);
    expect(find.text('Sisa Tagihan'), findsOneWidget);
    expect(find.text('Rp50.000'), findsWidgets);

    // Tab RIWAYAT menampilkan pembayaran awal & tombol tambah pembayaran.
    await tester.tap(find.text('RIWAYAT'));
    await tester.pumpAndSettle();
    expect(find.text('Pembayaran awal'), findsOneWidget);
    expect(find.text('Menunggu pelunasan'), findsOneWidget);
    expect(find.text('TAMBAH PEMBAYARAN'), findsOneWidget);

    // Cicilan pertama 20.000.
    await tester.tap(find.text('TAMBAH PEMBAYARAN'));
    await tester.pumpAndSettle();
    expect(find.text('Tambah Pembayaran'), findsOneWidget);
    await tester.enterText(
      find.byKey(const ValueKey('payment-amount-field')),
      '20000',
    );
    await tester.enterText(
      find.byKey(const ValueKey('payment-note-field')),
      'Cicilan pertama',
    );
    await tester.tap(find.text('Simpan'));
    await tester.pumpAndSettle();

    expect(trx.paid, 70000);
    expect(trx.status, 'BELUM LUNAS');
    expect(trx.remaining, 30000);
    expect(state.paymentsFor(trx.id), hasLength(2));
    expect(find.text('Pembayaran cicilan'), findsOneWidget);
    expect(find.textContaining('Rp20.000'), findsWidgets);
    expect(find.textContaining('Cicilan pertama'), findsOneWidget);

    // Pelunasan sisa 30.000 -> status LUNAS.
    await tester.tap(find.text('TAMBAH PEMBAYARAN'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('payment-note-field')),
      'Pelunasan',
    );
    await tester.tap(find.text('Simpan'));
    await tester.pumpAndSettle();

    expect(trx.paid, 100000);
    expect(trx.status, 'LUNAS');
    expect(trx.remaining, 0);
    expect(state.paymentsFor(trx.id), hasLength(3));
    expect(find.text('Pelunasan'), findsWidgets);
    expect(find.text('Transaksi lunas'), findsOneWidget);
    expect(find.text('TAMBAH PEMBAYARAN'), findsNothing);
  });
}
