import 'package:drift/native.dart';
import 'package:eco_pos/data/local/app_database.dart';
import 'package:eco_pos/data/repositories/repositories.dart';
import 'package:eco_pos/domain/numbering_generator.dart';
import 'package:eco_pos/main.dart';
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

void main() {
  setUpAll(_loadFonts);

  group('InvoiceNumberGenerator', () {
    test('mode Bawaan menghasilkan format IN/YYYYMMDD/TXK-XXX dan override manual',
        () {
      final date = DateTime(2026, 12, 31, 10, 0);
      expect(
        InvoiceNumberGenerator.generate(
          invoiceType: 'Bawaan',
          date: date,
          prefix: 'IN',
          existingInvoices: const [],
          defaultSequence: 0,
        ),
        'IN/20261231/TXK-DPE',
      );
      expect(
        InvoiceNumberGenerator.generate(
          invoiceType: 'Bawaan',
          date: date,
          prefix: 'EX',
          existingInvoices: const [],
          defaultSequence: 1,
        ),
        'EX/20261231/TXK-KLA',
      );
      expect(
        InvoiceNumberGenerator.generate(
          invoiceType: 'Tanggal + Urutan',
          date: date,
          prefix: 'IN',
          existingInvoices: const [],
          defaultSequence: 0,
          manual: '  CUSTOM/999  ',
        ),
        'CUSTOM/999',
      );
    });

    test('mode Tanggal + Urutan berurut per tanggal dan prefix IN/EX terpisah',
        () {
      final day1 = DateTime(2026, 12, 31, 10, 0);
      final day2 = DateTime(2027, 1, 1, 8, 0);
      final existing = [
        'IN/20261231/0001',
        'IN/20261231/0002', // misalnya dibatalkan -> tetap tidak dipakai ulang
        'EX/20261231/0001',
      ];

      expect(
        InvoiceNumberGenerator.generate(
          invoiceType: 'Tanggal + Urutan',
          date: day1,
          prefix: 'IN',
          existingInvoices: existing,
          defaultSequence: 0,
        ),
        'IN/20261231/0003',
      );
      expect(
        InvoiceNumberGenerator.generate(
          invoiceType: 'Tanggal + Urutan',
          date: day1,
          prefix: 'EX',
          existingInvoices: existing,
          defaultSequence: 0,
        ),
        'EX/20261231/0002',
      );
      expect(
        InvoiceNumberGenerator.generate(
          invoiceType: 'Tanggal + Urutan',
          date: day2,
          prefix: 'IN',
          existingInvoices: existing,
          defaultSequence: 0,
        ),
        'IN/20270101/0001',
      );
    });

    test('mode Angka Urut berurut global per prefix IN/EX', () {
      final date = DateTime(2027, 1, 1, 9, 0);
      final existing = ['IN-000001', 'IN-000005', 'EX-000002'];
      expect(
        InvoiceNumberGenerator.generate(
          invoiceType: 'Angka Urut',
          date: date,
          prefix: 'IN',
          existingInvoices: existing,
          defaultSequence: 0,
        ),
        'IN-000006',
      );
      expect(
        InvoiceNumberGenerator.generate(
          invoiceType: 'Angka Urut',
          date: date,
          prefix: 'EX',
          existingInvoices: existing,
          defaultSequence: 0,
        ),
        'EX-000003',
      );
    });
  });

  group('QueueNumberScheduler', () {
    test('jadwal Harian tidak reset sebelum jam reset, reset sekali sesudahnya',
        () {
      final yesterday = DateTime(2027, 1, 1, 15, 0);
      final beforeReset = DateTime(2027, 1, 2, 4, 59);
      final atReset = DateTime(2027, 1, 2, 5, 0);
      final laterSameDay = DateTime(2027, 1, 2, 10, 0);

      expect(
        QueueNumberScheduler.shouldReset(
          now: beforeReset,
          schedule: 'Harian',
          resetTime: '05.00',
          lastResetAt: yesterday,
        ),
        isFalse,
      );
      expect(
        QueueNumberScheduler.shouldReset(
          now: atReset,
          schedule: 'Harian',
          resetTime: '05.00',
          lastResetAt: yesterday,
        ),
        isTrue,
      );
      expect(
        QueueNumberScheduler.shouldReset(
          now: laterSameDay,
          schedule: 'Harian',
          resetTime: '05.00',
          lastResetAt: atReset,
        ),
        isFalse,
      );
    });

    test('jadwal Mingguan tetap reset saat toko buka hari Rabu melewati Senin',
        () {
      final lastFriday = DateTime(2027, 1, 1, 18, 0); // Jumat
      final wednesday = DateTime(2027, 1, 6, 9, 0); // Rabu (melewati Senin 4 Jan)
      final thursday = DateTime(2027, 1, 7, 9, 0);

      expect(
        QueueNumberScheduler.shouldReset(
          now: wednesday,
          schedule: 'Mingguan',
          resetTime: '05.00',
          lastResetAt: lastFriday,
        ),
        isTrue,
      );
      expect(
        QueueNumberScheduler.shouldReset(
          now: thursday,
          schedule: 'Mingguan',
          resetTime: '05.00',
          lastResetAt: wednesday,
        ),
        isFalse,
      );
    });

    test('jadwal Bulanan tetap reset saat toko buka tanggal 3', () {
      final lastMonth = DateTime(2026, 12, 28, 12, 0);
      final jan3 = DateTime(2027, 1, 3, 8, 0);
      final jan10 = DateTime(2027, 1, 10, 8, 0);

      expect(
        QueueNumberScheduler.shouldReset(
          now: jan3,
          schedule: 'Bulanan',
          resetTime: '05.00',
          lastResetAt: lastMonth,
        ),
        isTrue,
      );
      expect(
        QueueNumberScheduler.shouldReset(
          now: jan10,
          schedule: 'Bulanan',
          resetTime: '05.00',
          lastResetAt: jan3,
        ),
        isFalse,
      );
    });

    test('Jangan atur ulang tidak pernah melakukan reset', () {
      expect(
        QueueNumberScheduler.shouldReset(
          now: DateTime(2030, 5, 1, 12, 0),
          schedule: 'Jangan atur ulang',
          resetTime: '05.00',
          lastResetAt: DateTime(2026, 1, 1, 12, 0),
        ),
        isFalse,
      );
    });
  });

  test('invoice, antrian, dan reset harian bertahan di SQLite saat restart',
      () async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    final repos = EcoRepositories(db);
    addTearDown(db.close);

    final state1 = EcoState(repositories: repos);
    addTearDown(state1.dispose);
    await state1.initialize();

    state1.setSetting(() {
      state1.invoiceType = 'Tanggal + Urutan';
      state1.queueEnabled = true;
      state1.queueStartNumber = 1;
      state1.nextQueueNumber = 1;
      state1.queueResetSchedule = 'Harian';
      state1.queueResetTime = '05.00';
      state1.markQueueConfigured(DateTime(2027, 1, 1, 8, 0));
    });

    // Dua transaksi di hari yang sama -> invoice 0001/0002, antrian 1/2.
    state1.addToCart(state1.products.first);
    final t1 = state1.addTransaction(
      paid: state1.cartTotal,
      method: 'Cash',
      note: '',
      printNote: true,
      customer: 'Tidak ada',
      createdAt: DateTime(2027, 1, 1, 9, 0),
    );
    state1.addToCart(state1.products.first);
    final t2 = state1.addTransaction(
      paid: state1.cartTotal,
      method: 'Cash',
      note: '',
      printNote: true,
      customer: 'Tidak ada',
      createdAt: DateTime(2027, 1, 1, 11, 0),
    );
    // Pengeluaran manual tidak mengonsumsi nomor antrian.
    final ex1 = state1.addManualTransaction(
      type: 'EXPENSE',
      amount: 5000,
      note: 'Parkir',
      createdAt: DateTime(2027, 1, 1, 12, 0),
    );

    expect(t1.invoice, 'IN/20270101/0001');
    expect(t1.queueNumber, 1);
    expect(t2.invoice, 'IN/20270101/0002');
    expect(t2.queueNumber, 2);
    expect(ex1.invoice, 'EX/20270101/0001');
    expect(ex1.queueNumber, isNull);
    expect(state1.nextQueueNumber, 3);
    await state1.flushPendingWrites();

    // Simulasi restart: nomor invoice & antrian tetap terbaca.
    final state2 = EcoState(repositories: repos);
    addTearDown(state2.dispose);
    await state2.initialize();

    expect(state2.transactionById(t1.id)?.queueNumber, 1);
    expect(state2.transactionById(t2.id)?.queueNumber, 2);
    expect(state2.nextQueueNumber, 3);

    // Transaksi hari berikutnya setelah jam reset 05.00 -> antrian reset ke 1.
    state2.addToCart(state2.products.first);
    final t3 = state2.addTransaction(
      paid: state2.cartTotal,
      method: 'Cash',
      note: '',
      printNote: true,
      customer: 'Tidak ada',
      createdAt: DateTime(2027, 1, 2, 7, 30),
    );
    expect(t3.invoice, 'IN/20270102/0001');
    expect(t3.queueNumber, 1);
    expect(state2.nextQueueNumber, 2);
    await state2.flushPendingWrites();

    final state3 = EcoState(repositories: repos);
    addTearDown(state3.dispose);
    await state3.initialize();
    expect(state3.transactionById(t3.id)?.queueNumber, 1);
    expect(state3.nextQueueNumber, 2);
  });

  testWidgets(
      'Pengaturan Nomor Antrian & Invoice tampil di Checkout, Sukses, Struk, dan Detail',
      (tester) async {
    tester.view.physicalSize = const Size(360, 704);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final state = EcoState();
    addTearDown(state.dispose);

    await tester.pumpWidget(EcoApp(state: state, showSplash: false));
    await tester.pumpAndSettle();

    // Aktifkan Nomor Antrian & pilih Tanggal + Urutan di Pengaturan.
    await tester.tap(find.byKey(const ValueKey('nav-more')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pengaturan'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Nomor Antrian'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Aktifkan nomor antrian'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('SIMPAN'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Nomor Invoice'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Bawaan'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tanggal + Urutan'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('SIMPAN'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();

    // Kembali ke Beranda -> Pesanan Baru -> Checkout.
    await tester.tap(find.byIcon(Icons.arrow_back_rounded));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('nav-home')));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Pesanan Baru'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('1 Ds ABC Botol 200'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Rp73.000').last);
    await tester.pumpAndSettle();

    // Tab RINCIAN menampilkan preview antrian #001 (bukan hardcoded A-001).
    await tester.tap(find.text('RINCIAN'));
    await tester.pumpAndSettle();
    expect(find.text('#001'), findsOneWidget);
    expect(find.text('A-001'), findsNothing);

    // Bayar -> layar sukses menampilkan Antrian #001 & format Tanggal + Urutan.
    await tester.tap(find.text('BAYAR LUNAS'));
    await tester.pumpAndSettle();
    expect(find.text('Antrian #001'), findsOneWidget);
    expect(state.transactions.single.invoice, endsWith('/0001'));

    // Struk menampilkan No. Antrian #001.
    await tester.tap(find.text('STRUK'));
    await tester.pumpAndSettle();
    expect(find.text('No. Antrian'), findsOneWidget);
    expect(find.text('#001'), findsOneWidget);
    await tester.tap(find.text('TUTUP'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('SELESAI'));
    await tester.pumpAndSettle();

    // Detail Transaksi menampilkan Nomor Antrian #001.
    await tester.tap(find.byKey(const ValueKey('nav-today')));
    await tester.pumpAndSettle();
    await tester.tap(find.text(state.transactions.single.invoice));
    await tester.pumpAndSettle();
    expect(find.text('Nomor Antrian'), findsOneWidget);
    expect(find.text('#001'), findsOneWidget);

    // Transaksi berikutnya menampilkan preview #002.
    await tester.tap(find.byIcon(Icons.arrow_back_rounded));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('nav-home')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pesanan Baru'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('1 Ds ABC Botol 200'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Rp73.000').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('RINCIAN'));
    await tester.pumpAndSettle();
    expect(find.text('#002'), findsOneWidget);
  });
}
