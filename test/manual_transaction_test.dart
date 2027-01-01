import 'package:drift/native.dart';
import 'package:eco_pos/data/local/app_database.dart';
import 'package:eco_pos/data/repositories/repositories.dart';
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

  test(
    'transaksi manual tersimpan ke SQLite dengan tipe dan nominal',
    () async {
      final db = AppDatabase.forTesting(NativeDatabase.memory());
      final repos = EcoRepositories(db);
      addTearDown(db.close);

      final state1 = EcoState(repositories: repos);
      addTearDown(state1.dispose);
      await state1.initialize();

      final expense = state1.addManualTransaction(
        type: 'EXPENSE',
        amount: 25000,
        note: 'Beli plastik',
        createdAt: DateTime(2026, 12, 27, 10, 30),
      );
      final income = state1.addManualTransaction(
        type: 'INCOME',
        amount: 50000,
        note: 'Jasa antar',
        createdAt: DateTime(2026, 12, 27, 11, 15),
      );

      expect(expense.isExpense, isTrue);
      expect(expense.total, 25000);
      expect(expense.invoice, startsWith('EX/'));
      expect(income.isIncome, isTrue);
      expect(income.total, 50000);
      expect(income.invoice, startsWith('IN/'));

      expect(
        () => state1.addManualTransaction(type: 'EXPENSE', amount: 0),
        throwsArgumentError,
      );

      await state1.flushPendingWrites();

      final expenses = await repos.transactions.getAll(type: 'EXPENSE');
      expect(expenses, hasLength(1));
      expect(expenses.single.id, expense.id);
      expect(expenses.single.type, 'EXPENSE');
      expect(expenses.single.total, 25000);
      expect(expenses.single.items, isEmpty);
      expect(expenses.single.note, 'Beli plastik');
      expect(expenses.single.status, 'LUNAS');

      final incomes = await repos.transactions.getAll(type: 'INCOME');
      expect(incomes, hasLength(1));
      expect(incomes.single.id, income.id);
      expect(incomes.single.total, 50000);

      // Simulasi restart: tipe dan nominal tetap terbaca dari SQLite.
      final state2 = EcoState(repositories: repos);
      addTearDown(state2.dispose);
      await state2.initialize();

      final loadedExpense = state2.transactionById(expense.id);
      expect(loadedExpense, isNotNull);
      expect(loadedExpense!.type, 'EXPENSE');
      expect(loadedExpense.isExpense, isTrue);
      expect(loadedExpense.total, 25000);
      expect(loadedExpense.note, 'Beli plastik');

      final loadedIncome = state2.transactionById(income.id);
      expect(loadedIncome, isNotNull);
      expect(loadedIncome!.type, 'INCOME');
      expect(loadedIncome.total, 50000);
    },
  );

  testWidgets(
    'form pengeluaran dari Beranda tampil di Hari Ini sesuai filter',
    (tester) async {
      tester.view.physicalSize = const Size(360, 704);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final state = EcoState();
      addTearDown(state.dispose);

      await tester.pumpWidget(EcoApp(state: state, showSplash: false));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Pengeluaran'));
      await tester.pumpAndSettle();
      expect(find.text('Catat pengeluaran manual'), findsOneWidget);

      // Tombol simpan nonaktif sampai nominal diisi.
      await tester.tap(find.byKey(const ValueKey('manual-save')));
      await tester.pump();
      expect(state.transactions, isEmpty);

      await tester.enterText(
        find.byKey(const ValueKey('manual-amount')),
        '25000',
      );
      await tester.enterText(
        find.byKey(const ValueKey('manual-note')),
        'Beli plastik',
      );
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('manual-save')));
      await tester.pumpAndSettle();

      expect(state.transactions, hasLength(1));
      final saved = state.transactions.single;
      expect(saved.type, 'EXPENSE');
      expect(saved.total, 25000);
      expect(saved.note, 'Beli plastik');
      expect(
        find.textContaining('Pengeluaran Rp25.000 disimpan'),
        findsOneWidget,
      );
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();

      // Muncul di tab Hari Ini.
      await tester.tap(find.byKey(const ValueKey('nav-today')));
      await tester.pumpAndSettle();
      expect(find.text('Beli plastik'), findsOneWidget);
      expect(find.text('-Rp25.000'), findsOneWidget);
      expect(find.text('PENGELUARAN'), findsOneWidget);

      // Nonaktifkan filter Pengeluaran -> pengeluaran disembunyikan.
      await tester.tap(find.byIcon(Icons.tune_rounded));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Pengeluaran'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('TERAPKAN'));
      await tester.pumpAndSettle();

      expect(find.text('Transaksi'), findsOneWidget);
      expect(find.text('Beli plastik'), findsNothing);
      expect(find.text('Tidak ada transaksi'), findsOneWidget);
    },
  );

  testWidgets('laporan menghitung pendapatan, pengeluaran, dan laba manual', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 704);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final state = EcoState();
    addTearDown(state.dispose);
    final now = DateTime.now();
    state.addManualTransaction(
      type: 'EXPENSE',
      amount: 10000,
      note: 'Biaya kebersihan',
      createdAt: now,
    );
    state.addManualTransaction(
      type: 'INCOME',
      amount: 30000,
      note: 'Jasa antar',
      createdAt: now,
    );

    await tester.pumpWidget(EcoApp(state: state, showSplash: false));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('nav-report')));
    await tester.pumpAndSettle();

    // Pilih periode Hari Ini.
    await tester.tap(find.byIcon(Icons.tune_rounded));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Hari Ini'));
    await tester.pumpAndSettle();

    expect(find.text('Pendapatan'), findsOneWidget);
    expect(find.text('Rp30.000'), findsOneWidget);
    expect(find.text('Pengeluaran'), findsOneWidget);
    expect(find.text('Rp10.000'), findsOneWidget);
    expect(find.text('Laba'), findsOneWidget);
    expect(find.text('Rp20.000'), findsOneWidget);
  });
}
