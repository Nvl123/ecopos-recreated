import 'dart:typed_data';

import 'package:excel/excel.dart';

import '../models.dart';
import '../utils/format.dart';

/// MIME type for Excel workbooks (.xlsx).
const String transactionExportMimeType =
    'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';

/// Generated workbook ready to be saved, shared, or archived.
class TransactionExportFile {
  const TransactionExportFile({
    required this.fileName,
    required this.bytes,
    required this.startDate,
    required this.endDate,
    required this.includeDetails,
    required this.transactionCount,
    required this.itemCount,
    required this.totalAmount,
  });

  final String fileName;
  final Uint8List bytes;
  final DateTime startDate;
  final DateTime endDate;
  final bool includeDetails;
  final int transactionCount;
  final int itemCount;
  final int totalAmount;

  int get sizeBytes => bytes.length;
}

/// Builds the transaction export workbook used by [ExportDataScreen].
///
/// Expense transactions are always excluded. Only income transactions whose
/// date falls inside the inclusive [startDate]..[endDate] range are exported.
class TransactionExporter {
  const TransactionExporter._();

  static List<TransactionRecord> filterTransactions({
    required Iterable<TransactionRecord> transactions,
    required DateTime startDate,
    required DateTime endDate,
  }) {
    final from = DateTime(startDate.year, startDate.month, startDate.day);
    final to = DateTime(endDate.year, endDate.month, endDate.day);
    final filtered = transactions.where((trx) {
      if (trx.isExpense) return false;
      final day = DateTime(
        trx.createdAt.year,
        trx.createdAt.month,
        trx.createdAt.day,
      );
      return !day.isBefore(from) && !day.isAfter(to);
    }).toList();
    filtered.sort((a, b) {
      final byDate = a.createdAt.compareTo(b.createdAt);
      if (byDate != 0) return byDate;
      return a.invoice.compareTo(b.invoice);
    });
    return filtered;
  }

  static TransactionExportFile build({
    required Iterable<TransactionRecord> transactions,
    required DateTime startDate,
    required DateTime endDate,
    required bool includeDetails,
  }) {
    final filtered = filterTransactions(
      transactions: transactions,
      startDate: startDate,
      endDate: endDate,
    );
    final itemCount = includeDetails
        ? filtered.fold<int>(0, (sum, trx) => sum + trx.items.length)
        : 0;
    final totalAmount = filtered.fold<int>(0, (sum, trx) => sum + trx.total);
    final bytes = _buildWorkbook(filtered, includeDetails: includeDetails);
    final fileName =
        'transaksi_eco_pos_${compactDate(startDate)}_${compactDate(endDate)}.xlsx';

    return TransactionExportFile(
      fileName: fileName,
      bytes: bytes,
      startDate: startDate,
      endDate: endDate,
      includeDetails: includeDetails,
      transactionCount: filtered.length,
      itemCount: itemCount,
      totalAmount: totalAmount,
    );
  }

  static Uint8List _buildWorkbook(
    List<TransactionRecord> transactions, {
    required bool includeDetails,
  }) {
    final excel = Excel.createExcel();
    final defaultSheet = excel.getDefaultSheet();
    if (defaultSheet != null &&
        defaultSheet != 'Transaksi' &&
        excel.tables.containsKey(defaultSheet)) {
      excel.rename(defaultSheet, 'Transaksi');
    }

    final summarySheet = excel['Transaksi'];
    _writeSummarySheet(summarySheet, transactions);

    if (includeDetails) {
      final detailSheet = excel['Rincian Produk'];
      _writeDetailSheet(detailSheet, transactions);
    }

    final encoded = excel.encode();
    if (encoded == null) {
      throw StateError('Gagal membuat berkas XLSX.');
    }
    return Uint8List.fromList(encoded);
  }

  static const _summaryHeaders = <String>[
    'No',
    'Invoice',
    'Tanggal',
    'Waktu',
    'Pelanggan',
    'Metode Pembayaran',
    'Status',
    'Jumlah Item',
    'Subtotal',
    'Diskon',
    'Pengiriman',
    'Layanan',
    'Pajak',
    'Total',
    'Dibayar',
    'Sisa Tagihan',
    'Catatan',
  ];

  static void _writeSummarySheet(
    Sheet sheet,
    List<TransactionRecord> transactions,
  ) {
    _writeHeader(sheet, _summaryHeaders);
    _setColumnWidths(sheet, const [
      5,
      18,
      13,
      9,
      20,
      19,
      15,
      11,
      13,
      11,
      12,
      12,
      11,
      13,
      13,
      12,
      26,
    ]);

    final moneyStyle = CellStyle(numberFormat: NumFormat.standard_3);
    var rowIndex = 1;
    for (var i = 0; i < transactions.length; i++) {
      final trx = transactions[i];
      final row = <CellValue?>[
        IntCellValue(i + 1),
        TextCellValue(trx.invoice),
        TextCellValue(formatTanggalPendek(trx.createdAt)),
        TextCellValue(formatJamMenit(trx.createdAt)),
        TextCellValue(trx.customer),
        TextCellValue(trx.method),
        TextCellValue(trx.status),
        DoubleCellValue(trx.totalQty),
        IntCellValue(trx.subtotal),
        IntCellValue(trx.discountAmount),
        IntCellValue(trx.shippingFee),
        IntCellValue(trx.serviceFee),
        IntCellValue(trx.taxAmount),
        IntCellValue(trx.total),
        IntCellValue(trx.paid),
        IntCellValue(trx.remaining),
        TextCellValue(trx.note),
      ];
      sheet.appendRow(row);
      _applyMoneyStyle(sheet, rowIndex, row, moneyStyle);
      rowIndex++;
    }
  }

  static const _detailHeaders = <String>[
    'No',
    'Invoice',
    'Tanggal',
    'Produk',
    'Varian',
    'SKU',
    'Kategori',
    'Satuan',
    'Qty',
    'Harga Satuan',
    'Subtotal',
    'Modal',
    'Laba',
  ];

  static void _writeDetailSheet(
    Sheet sheet,
    List<TransactionRecord> transactions,
  ) {
    _writeHeader(sheet, _detailHeaders);
    _setColumnWidths(sheet, const [
      5,
      18,
      13,
      28,
      18,
      16,
      17,
      10,
      8,
      13,
      13,
      12,
      12,
    ]);

    final moneyStyle = CellStyle(numberFormat: NumFormat.standard_3);
    var rowIndex = 1;
    var lineNumber = 1;
    for (final trx in transactions) {
      for (final item in trx.items) {
        final variant = item.variant;
        final sku = (variant?.sku.isNotEmpty ?? false)
            ? variant!.sku
            : item.product.sku;
        final row = <CellValue?>[
          IntCellValue(lineNumber),
          TextCellValue(trx.invoice),
          TextCellValue(formatTanggalPendek(trx.createdAt)),
          TextCellValue(item.product.name),
          TextCellValue(variant?.name ?? '-'),
          TextCellValue(sku.isEmpty ? '-' : sku),
          TextCellValue(item.product.category),
          TextCellValue(item.unitName),
          DoubleCellValue(item.qty),
          IntCellValue(item.unitPrice),
          IntCellValue(item.subtotal),
          IntCellValue(item.totalCost),
          IntCellValue(item.subtotal - item.totalCost),
        ];
        sheet.appendRow(row);
        _applyMoneyStyle(sheet, rowIndex, row, moneyStyle, startColumn: 9);
        rowIndex++;
        lineNumber++;
      }
    }
  }

  static void _writeHeader(Sheet sheet, List<String> headers) {
    sheet.appendRow(headers.map(TextCellValue.new).toList(growable: false));
    final headerStyle = CellStyle(
      bold: true,
      fontColorHex: ExcelColor.white,
      backgroundColorHex: ExcelColor.fromHexString('FF1B5E20'),
      horizontalAlign: HorizontalAlign.Center,
      verticalAlign: VerticalAlign.Center,
    );
    for (var column = 0; column < headers.length; column++) {
      sheet
              .cell(
                CellIndex.indexByColumnRow(columnIndex: column, rowIndex: 0),
              )
              .cellStyle =
          headerStyle;
    }
  }

  static void _applyMoneyStyle(
    Sheet sheet,
    int rowIndex,
    List<CellValue?> row,
    CellStyle style, {
    int startColumn = 0,
  }) {
    for (var column = startColumn; column < row.length; column++) {
      if (row[column] is! IntCellValue) continue;
      sheet
              .cell(
                CellIndex.indexByColumnRow(
                  columnIndex: column,
                  rowIndex: rowIndex,
                ),
              )
              .cellStyle =
          style;
    }
  }

  static void _setColumnWidths(Sheet sheet, List<double> widths) {
    for (var column = 0; column < widths.length; column++) {
      sheet.setColumnWidth(column, widths[column]);
    }
  }
}
