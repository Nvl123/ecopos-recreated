import 'dart:convert';

import 'package:eco_pos/data/cloud/cloud_auth_controller.dart';
import 'package:eco_pos/data/cloud/session_store.dart';
import 'package:eco_pos/data/export/transaction_export_handler.dart';
import 'package:eco_pos/domain/transaction_export.dart';
import 'package:eco_pos/models.dart';
import 'package:eco_pos/screens/export_data_screen.dart';
import 'package:eco_pos/state.dart';
import 'package:eco_pos/theme.dart';
import 'package:excel/excel.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fake_cloud_auth_api.dart';

Future<void> _loadFonts() async {
  final loader = FontLoader('Roboto')
    ..addFont(rootBundle.load('assets/fonts/Roboto-Light.ttf'))
    ..addFont(rootBundle.load('assets/fonts/Roboto-Regular.ttf'))
    ..addFont(rootBundle.load('assets/fonts/Roboto-Medium.ttf'))
    ..addFont(rootBundle.load('assets/fonts/Roboto-Bold.ttf'))
    ..addFont(rootBundle.load('assets/fonts/Roboto-Black.ttf'));
  await loader.load();
}

List<TransactionRecord> _sampleTransactions() {
  const product = Product(
    id: 'p1',
    name: 'Kopi Susu',
    sku: 'KS-01',
    category: 'Minuman',
    price: 15000,
    costPrice: 8000,
    unit: 'pcs',
    trackStock: true,
  );
  const variant = ProductVariant(
    id: 'v1',
    name: 'Large',
    sku: 'KS-L',
    price: 20000,
    costPrice: 10000,
    unit: 'pcs',
    trackStock: true,
  );
  return [
    TransactionRecord(
      id: 't1',
      invoice: 'IN/001',
      items: [
        CartItem(product: product, qty: 2),
        CartItem(product: product, variant: variant),
      ],
      paid: 50000,
      method: 'Cash',
      createdAt: DateTime(2027, 1, 1, 9, 15),
      customer: 'Budi',
      note: 'Pagi',
      subtotalAmount: 50000,
      totalAmount: 50000,
      totalCostAmount: 26000,
      status: 'LUNAS',
    ),
    TransactionRecord(
      id: 't2',
      invoice: 'IN/002',
      items: [CartItem(product: product)],
      paid: 10000,
      method: 'QRIS',
      createdAt: DateTime(2027, 1, 2, 23, 59),
      subtotalAmount: 15000,
      totalAmount: 15000,
      totalCostAmount: 8000,
      status: 'BELUM LUNAS',
    ),
    TransactionRecord(
      id: 'e1',
      invoice: 'EX/001',
      items: const [],
      paid: 10000,
      method: 'Manual',
      createdAt: DateTime(2027, 1, 1, 10),
      type: 'EXPENSE',
      totalAmount: 10000,
    ),
    TransactionRecord(
      id: 't-out',
      invoice: 'IN/003',
      items: [CartItem(product: product)],
      paid: 15000,
      method: 'Cash',
      createdAt: DateTime(2027, 1, 3, 0, 1),
      totalAmount: 15000,
    ),
    TransactionRecord(
      id: 't-before',
      invoice: 'IN/004',
      items: [CartItem(product: product)],
      paid: 15000,
      method: 'Cash',
      createdAt: DateTime(2026, 12, 31, 23, 59),
      totalAmount: 15000,
    ),
  ];
}

String _cellText(Sheet sheet, int row, int column) {
  final value = sheet
      .cell(CellIndex.indexByColumnRow(columnIndex: column, rowIndex: row))
      .value;
  if (value is TextCellValue) return value.value.text ?? '';
  if (value is IntCellValue) return value.value.toString();
  if (value is DoubleCellValue) return value.value.toString();
  return '';
}

class _FakeExportHandler implements TransactionExportHandler {
  final List<
    ({
      TransactionExportFile file,
      bool archiveToCloud,
      String? token,
      Rect? origin,
    })
  >
  calls = [];

  String? archiveError;
  Object? deliverError;

  @override
  Future<TransactionExportOutcome> deliver({
    required TransactionExportFile file,
    required bool archiveToCloud,
    String? token,
    Rect? sharePositionOrigin,
  }) async {
    if (deliverError != null) throw deliverError!;
    calls.add((
      file: file,
      archiveToCloud: archiveToCloud,
      token: token,
      origin: sharePositionOrigin,
    ));
    final archived = archiveToCloud && token != null && archiveError == null;
    return TransactionExportOutcome(
      file: file,
      archiveKey: archived ? 'export_test.xlsx' : null,
      archiveUrl: archived ? '/media/export_test.xlsx' : null,
      archiveError: archiveToCloud && token != null ? archiveError : null,
    );
  }

  @override
  void dispose() {}
}

Future<void> _pumpExportScreen(
  WidgetTester tester, {
  required EcoState state,
  required TransactionExportHandler handler,
}) async {
  tester.view.physicalSize = const Size(360, 704);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    EcoScope(
      state: state,
      child: MaterialApp(
        theme: buildEcoTheme(),
        home: ExportDataScreen(handler: handler),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(_loadFonts);

  group('TransactionExporter', () {
    test('menyaring rentang tanggal inklusif dan mengecualikan pengeluaran', () {
      final filtered = TransactionExporter.filterTransactions(
        transactions: _sampleTransactions(),
        startDate: DateTime(2027, 1, 1, 15),
        endDate: DateTime(2027, 1, 2, 1),
      );

      expect(filtered.map((trx) => trx.invoice).toList(), [
        'IN/001',
        'IN/002',
      ]);
    });

    test('menghasilkan workbook XLSX nyata dengan sheet rincian opsional', () {
      final file = TransactionExporter.build(
        transactions: _sampleTransactions(),
        startDate: DateTime(2027, 1, 1),
        endDate: DateTime(2027, 1, 2),
        includeDetails: true,
      );

      expect(file.fileName, 'transaksi_eco_pos_20270101_20270102.xlsx');
      expect(file.transactionCount, 2);
      expect(file.itemCount, 3);
      expect(file.totalAmount, 65000);
      expect(file.bytes.take(4).toList(), [0x50, 0x4b, 0x03, 0x04]);

      final decoded = Excel.decodeBytes(file.bytes);
      expect(decoded.tables.keys, containsAll(['Transaksi', 'Rincian Produk']));
      expect(decoded.tables.keys, hasLength(2));

      final summary = decoded.tables['Transaksi']!;
      expect(_cellText(summary, 0, 0), 'No');
      expect(_cellText(summary, 0, 1), 'Invoice');
      expect(_cellText(summary, 1, 1), 'IN/001');
      expect(_cellText(summary, 1, 4), 'Budi');
      expect(_cellText(summary, 1, 13), '50000');
      expect(_cellText(summary, 1, 15), '0');
      expect(_cellText(summary, 2, 1), 'IN/002');
      expect(_cellText(summary, 2, 13), '15000');
      expect(_cellText(summary, 2, 15), '5000');
      expect(summary.maxRows, 3);

      final detail = decoded.tables['Rincian Produk']!;
      expect(_cellText(detail, 0, 3), 'Produk');
      expect(_cellText(detail, 1, 1), 'IN/001');
      expect(_cellText(detail, 1, 3), 'Kopi Susu');
      expect(_cellText(detail, 1, 4), '-');
      expect(_cellText(detail, 1, 5), 'KS-01');
      expect(_cellText(detail, 2, 4), 'Large');
      expect(_cellText(detail, 2, 5), 'KS-L');
      expect(_cellText(detail, 2, 12), '10000');
      expect(_cellText(detail, 3, 1), 'IN/002');
      expect(detail.maxRows, 4);
    });

    test('tanpa rincian produk hanya membuat sheet Transaksi', () {
      final file = TransactionExporter.build(
        transactions: _sampleTransactions(),
        startDate: DateTime(2027, 1, 1),
        endDate: DateTime(2027, 1, 2),
        includeDetails: false,
      );

      expect(file.includeDetails, isFalse);
      expect(file.itemCount, 0);
      expect(file.transactionCount, 2);

      final decoded = Excel.decodeBytes(file.bytes);
      expect(decoded.tables.keys, ['Transaksi']);
      expect(decoded.tables['Transaksi']!.maxRows, 3);
    });
  });

  group('ExportDataScreen', () {
    testWidgets(
      'mengekspor transaksi hari ini dan mengecualikan pengeluaran',
      (tester) async {
        final state = EcoState();
        addTearDown(state.dispose);
        final now = DateTime.now();
        final today = DateTime(now.year, now.month, now.day, 10);
        final yesterday = DateTime(
          now.year,
          now.month,
          now.day,
        ).subtract(const Duration(days: 1)).add(const Duration(hours: 23));

        state.addManualTransaction(
          type: 'INCOME',
          amount: 50000,
          note: 'Jasa antar',
          createdAt: today,
        );
        state.addManualTransaction(
          type: 'INCOME',
          amount: 25000,
          note: 'Parkir',
          createdAt: today.add(const Duration(hours: 1)),
        );
        state.addManualTransaction(
          type: 'EXPENSE',
          amount: 10000,
          note: 'Beli plastik',
          createdAt: today.add(const Duration(hours: 2)),
        );
        state.addManualTransaction(
          type: 'INCOME',
          amount: 70000,
          note: 'Kemarin',
          createdAt: yesterday,
        );

        final handler = _FakeExportHandler();
        await _pumpExportScreen(tester, state: state, handler: handler);

        expect(find.text('2 transaksi · Rp75.000'), findsOneWidget);

        await tester.tap(
          find.byKey(const ValueKey('export-submit-button')),
        );
        await tester.pumpAndSettle();

        expect(handler.calls, hasLength(1));
        final call = handler.calls.single;
        expect(call.file.transactionCount, 2);
        expect(call.file.fileName, startsWith('transaksi_eco_pos_'));
        expect(call.file.includeDetails, isTrue);
        expect(call.archiveToCloud, isFalse);
        expect(call.token, isNull);

        final decoded = Excel.decodeBytes(call.file.bytes);
        expect(decoded.tables['Transaksi']!.maxRows, 3);
        expect(find.text('Ekspor Selesai'), findsOneWidget);
        expect(
          find.textContaining('2 transaksi dengan 0 rincian produk'),
          findsOneWidget,
        );
        await tester.tap(find.text('Mengerti'));
        await tester.pumpAndSettle();
      },
    );

    testWidgets(
      'opsi rincian dan arsip Cloud mengikuti sesi akun toko',
      (tester) async {
        final auth = CloudAuthController(
          api: FakeCloudAuthApi(),
          sessionStore: InMemorySessionStore(
            jsonEncode(sampleCloudSession(token: 'token-arsip').toJson()),
          ),
        );
        final state = EcoState(auth: auth);
        addTearDown(state.dispose);
        await state.auth.restoreSession();
        expect(state.auth.isSignedIn, isTrue);

        final now = DateTime.now();
        state.addManualTransaction(
          type: 'INCOME',
          amount: 40000,
          note: 'Penjualan',
          createdAt: DateTime(now.year, now.month, now.day, 9),
        );

        final handler = _FakeExportHandler();
        await _pumpExportScreen(tester, state: state, handler: handler);

        await tester.tap(
          find.byKey(const ValueKey('export-archive-switch')),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Masukkan rincian produk pada transaksi'));
        await tester.pumpAndSettle();

        await tester.tap(
          find.byKey(const ValueKey('export-submit-button')),
        );
        await tester.pumpAndSettle();

        expect(handler.calls, hasLength(1));
        final call = handler.calls.single;
        expect(call.file.includeDetails, isFalse);
        expect(call.archiveToCloud, isTrue);
        expect(call.token, 'token-arsip');
        expect(find.text('Ekspor Selesai'), findsOneWidget);
        expect(
          find.textContaining('tanpa rincian produk'),
          findsOneWidget,
        );
        expect(
          find.textContaining('Arsip Cloud tersimpan dengan kunci'),
          findsOneWidget,
        );
      },
    );

    testWidgets('menampilkan pesan bila tidak ada transaksi pada rentang', (
      tester,
    ) async {
      final state = EcoState();
      addTearDown(state.dispose);
      final now = DateTime.now();
      state.addManualTransaction(
        type: 'EXPENSE',
        amount: 15000,
        note: 'Hanya pengeluaran',
        createdAt: DateTime(now.year, now.month, now.day, 9),
      );
      final handler = _FakeExportHandler();
      await _pumpExportScreen(tester, state: state, handler: handler);

      expect(find.text('0 transaksi · Rp0'), findsOneWidget);
      await tester.tap(
        find.byKey(const ValueKey('export-submit-button')),
      );
      await tester.pumpAndSettle();

      expect(handler.calls, isEmpty);
      expect(
        find.textContaining('Tidak ada transaksi pemasukan pada rentang'),
        findsOneWidget,
      );
    });

    testWidgets('menampilkan kegagalan arsip Cloud tanpa membatalkan ekspor', (
      tester,
    ) async {
      final auth = CloudAuthController(
        api: FakeCloudAuthApi(),
        sessionStore: InMemorySessionStore(
          jsonEncode(sampleCloudSession(token: 'token-arsip').toJson()),
        ),
      );
      final state = EcoState(auth: auth);
      addTearDown(state.dispose);
      await state.auth.restoreSession();

      final now = DateTime.now();
      state.addManualTransaction(
        type: 'INCOME',
        amount: 20000,
        note: 'Penjualan',
        createdAt: DateTime(now.year, now.month, now.day, 9),
      );

      final handler = _FakeExportHandler()
        ..archiveError = 'Server Cloud sedang gangguan.';
      await _pumpExportScreen(tester, state: state, handler: handler);

      await tester.tap(
        find.byKey(const ValueKey('export-archive-switch')),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('export-submit-button')),
      );
      await tester.pumpAndSettle();

      expect(handler.calls, hasLength(1));
      expect(
        find.textContaining('Arsip Cloud gagal: Server Cloud sedang gangguan.'),
        findsOneWidget,
      );
    });
  });
}
