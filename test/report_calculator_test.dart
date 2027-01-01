import 'package:eco_pos/domain/report_calculator.dart';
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

void main() {
  setUpAll(_loadFonts);

  const kopi = Product(
    id: 'p-kopi',
    name: 'Kopi Tubruk',
    sku: 'KP1',
    category: 'Minuman',
    price: 10000,
    costPrice: 4000,
    unit: 'cup',
  );
  const gula = Product(
    id: 'p-gula',
    name: 'Gula Merah',
    sku: 'GL1',
    category: 'Bahan',
    price: 20000,
    costPrice: 12000,
    unit: 'kg',
  );

  group('ReportCalculator', () {
    test('resolveRange mendukung today, lastWeek, thisMonth, dan custom terbalik',
        () {
      final now = DateTime(2027, 1, 6, 10, 0); // Rabu

      final today = ReportCalculator.resolveRange(
        period: ReportPeriod.today,
        now: now,
      );
      expect(today.start, DateTime(2027, 1, 6));
      expect(today.end, DateTime(2027, 1, 6));

      final lastWeek = ReportCalculator.resolveRange(
        period: ReportPeriod.lastWeek,
        now: now,
      );
      expect(lastWeek.start, DateTime(2026, 12, 27)); // Minggu
      expect(lastWeek.end, DateTime(2027, 1, 2)); // Sabtu

      final thisMonth = ReportCalculator.resolveRange(
        period: ReportPeriod.thisMonth,
        now: now,
      );
      expect(thisMonth.start, DateTime(2027, 1, 1));
      expect(thisMonth.end, DateTime(2027, 1, 31));

      final custom = ReportCalculator.resolveRange(
        period: ReportPeriod.custom,
        now: now,
        customStart: DateTime(2027, 1, 10),
        customEnd: DateTime(2027, 1, 3),
      );
      expect(custom.start, DateTime(2027, 1, 3));
      expect(custom.end, DateTime(2027, 1, 10));
      expect(custom.title, 'Atur Rentang');
    });

    test('compute menghitung unsettled, pendapatan, pengeluaran, modal, laba, dan peringkat',
        () {
      final range = ReportRange(
        start: DateTime(2027, 1, 1),
        end: DateTime(2027, 1, 5),
        title: 'Atur Rentang',
      );
      final transactions = [
        // Lunas: 2 cup kopi (20k, modal 8k)
        TransactionRecord(
          id: 't1',
          invoice: 'IN/1',
          items: [CartItem(product: kopi, qty: 2)],
          paid: 20000,
          method: 'Cash',
          createdAt: DateTime(2027, 1, 2, 9),
        ),
        // Belum Lunas: 1.5 kg gula (30k, modal 18k), DP 10k -> sisa 20k
        TransactionRecord(
          id: 't2',
          invoice: 'IN/2',
          items: [CartItem(product: gula, qty: 1.5)],
          paid: 10000,
          method: 'Cash',
          status: 'BELUM LUNAS',
          createdAt: DateTime(2027, 1, 3, 10),
        ),
        // Pengeluaran manual 5k (tidak masuk peringkat produk/kategori)
        TransactionRecord(
          id: 't3',
          invoice: 'EX/1',
          items: const [],
          paid: 5000,
          method: 'Manual',
          type: 'EXPENSE',
          totalAmount: 5000,
          createdAt: DateTime(2027, 1, 4, 11),
        ),
        // Dibatalkan (dikecualikan)
        TransactionRecord(
          id: 't4',
          invoice: 'IN/3',
          items: [CartItem(product: kopi, qty: 10)],
          paid: 100000,
          method: 'Cash',
          status: 'DIBATALKAN',
          createdAt: DateTime(2027, 1, 4, 12),
        ),
        // Di luar rentang (dikecualikan)
        TransactionRecord(
          id: 't5',
          invoice: 'IN/4',
          items: [CartItem(product: kopi, qty: 5)],
          paid: 50000,
          method: 'Cash',
          createdAt: DateTime(2026, 12, 25, 12),
        ),
      ];

      final summary = ReportCalculator.compute(
        transactions: transactions,
        range: range,
      );

      expect(summary.transactionCount, 3);
      expect(summary.unsettledCount, 1);
      expect(summary.unsettledAmount, 20000);
      expect(summary.revenue, 50000);
      expect(summary.expense, 5000);
      expect(summary.totalCost, 26000);
      expect(summary.profit, 19000); // 50k - 26k - 5k

      expect(summary.topProducts, hasLength(2));
      expect(summary.topProducts.first.name, 'Kopi Tubruk');
      expect(summary.topProducts.first.qty, 2.0);
      expect(summary.topProducts.first.profit, 12000);
      expect(summary.topProducts[1].name, 'Gula Merah');
      expect(summary.topProducts[1].qty, 1.5);
      expect(summary.topProducts[1].profit, 12000);

      expect(summary.topCategories, hasLength(2));
      expect(summary.topCategories.first.category, 'Bahan'); // 30k > 20k
      expect(summary.topCategories.first.sharePercent, 60.0);
      expect(summary.topCategories[1].category, 'Minuman');
      expect(summary.topCategories[1].sharePercent, 40.0);
    });
  });

  testWidgets('Laporan mendukung periode custom dan drill-down lengkap',
      (tester) async {
    tester.view.physicalSize = const Size(360, 704);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final state = EcoState();
    addTearDown(state.dispose);
    state.addProduct(kopi);
    state.addProduct(gula);

    final now = DateTime.now();
    // Transaksi 1: Kopi 3x = 30.000 (lunas, modal 12.000, laba 18.000)
    state.addToCart(kopi);
    state.setCartQty(kopi.id, 3);
    state.addTransaction(
      paid: 30000,
      method: 'Cash',
      note: 'Lunas',
      printNote: true,
      customer: 'Tidak ada',
      createdAt: now,
    );
    // Transaksi 2: Gula 1.5 kg = 30.000 (DP 10.000 -> unsettled 20.000)
    state.addToCart(gula, qty: 1.5);
    final kasbon = state.addTransaction(
      paid: 10000,
      method: 'Cash',
      note: 'Kasbon',
      printNote: true,
      customer: 'Bu Ani',
      createdAt: now,
    );

    await tester.pumpWidget(EcoApp(state: state, showSplash: false));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('nav-report')));
    await tester.pumpAndSettle();

    // Pilih Atur Rentang (default 7 hari terakhir s.d. hari ini)
    await tester.tap(find.byIcon(Icons.tune_rounded));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Atur Rentang'));
    await tester.pumpAndSettle();
    expect(find.text('Atur Rentang Laporan'), findsOneWidget);
    await tester.tap(find.text('TERAPKAN'));
    await tester.pumpAndSettle();

    expect(find.text('Atur Rentang'), findsOneWidget);
    expect(find.text('Rp20.000'), findsWidgets); // unsettled 20k

    // Drill-down Unsettled -> hanya menampilkan transaksi kasbon
    await tester.tap(find.text('Unsettled'));
    await tester.pumpAndSettle();
    expect(find.text(kasbon.invoice), findsOneWidget);
    expect(find.text('Sisa Rp20.000'), findsOneWidget);
    await tester.tap(find.text(kasbon.invoice));
    await tester.pumpAndSettle();
    expect(find.text('BELUM LUNAS'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.arrow_back_rounded));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.arrow_back_rounded));
    await tester.pumpAndSettle();

    // Drill-down Produk Terlaku -> pencarian & sort Laba
    await tester.ensureVisible(find.text('PRODUK TERLAKU'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('PRODUK TERLAKU'));
    await tester.pumpAndSettle();
    expect(find.text('Produk Terlaku'), findsOneWidget);
    expect(find.text('1. Kopi Tubruk'), findsOneWidget);
    expect(find.text('2. Gula Merah'), findsOneWidget);
    await tester.tap(find.text('Laba').first);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Gula');
    await tester.pumpAndSettle();
    expect(find.textContaining('Gula Merah'), findsOneWidget);
    expect(find.textContaining('Kopi Tubruk'), findsNothing);
    await tester.tap(find.byIcon(Icons.arrow_back_rounded));
    await tester.pumpAndSettle();

    // Drill-down Kategori Terlaku
    await tester.ensureVisible(find.text('KATEGORI TERLAKU'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('KATEGORI TERLAKU'));
    await tester.pumpAndSettle();
    expect(find.text('Kategori Terlaku'), findsOneWidget);
    expect(find.text('Minuman'), findsOneWidget);
    expect(find.text('Bahan'), findsOneWidget);
    expect(find.text('50%'), findsNWidgets(2));
  });
}
