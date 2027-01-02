import 'dart:convert';
import 'dart:typed_data';

import 'package:csv/csv.dart';
import 'package:excel/excel.dart';
import 'package:uuid/uuid.dart';

import '../models.dart';

const Uuid _uuid = Uuid();

/// Template workbook that can be filled and imported back into ECO POS.
class ProductImportTemplateFile {
  const ProductImportTemplateFile({
    required this.fileName,
    required this.bytes,
  });

  final String fileName;
  final Uint8List bytes;
}

class ProductImportTemplate {
  const ProductImportTemplate._();

  static const String fileName = 'template_impor_produk_eco_pos.xlsx';

  static const List<String> productHeaders = [
    'name',
    'sku',
    'barcode',
    'category',
    'sales_price',
    'product_cost',
    'stock',
    'warning_limit',
    'unit',
    'featured',
    'unlimited',
    'image',
  ];

  static const List<String> variantHeaders = [
    'parent_sku',
    'name',
    'sku',
    'barcode',
    'sales_price',
    'product_cost',
    'stock',
    'warning_limit',
    'unit',
    'unlimited',
    'image',
  ];

  static const List<String> wholesaleHeaders = [
    'parent_sku',
    'minimum_qty',
    'sales_price',
  ];

  static const List<String> optionHeaders = [
    'parent_sku',
    'title',
    'name',
    'sales_price',
    'product_cost',
  ];

  static ProductImportTemplateFile build() {
    final excel = Excel.createExcel();
    final defaultSheet = excel.getDefaultSheet();
    if (defaultSheet != null &&
        defaultSheet != 'product' &&
        excel.tables.containsKey(defaultSheet)) {
      excel.rename(defaultSheet, 'product');
    }

    _writeSheet(excel['product'], productHeaders, const [
      32,
      16,
      18,
      18,
      13,
      13,
      10,
      13,
      10,
      10,
      10,
      20,
    ]);
    _writeSheet(excel['product_variant'], variantHeaders, const [
      16,
      28,
      16,
      18,
      13,
      13,
      10,
      13,
      10,
      10,
      20,
    ]);
    _writeSheet(excel['product_wholesale'], wholesaleHeaders, const [
      16,
      14,
      13,
    ]);
    _writeSheet(excel['product_option'], optionHeaders, const [
      16,
      18,
      28,
      13,
      13,
    ]);

    final encoded = excel.encode();
    if (encoded == null) {
      throw StateError('Gagal membuat template impor produk.');
    }
    return ProductImportTemplateFile(
      fileName: fileName,
      bytes: Uint8List.fromList(encoded),
    );
  }

  static void _writeSheet(
    Sheet sheet,
    List<String> headers,
    List<double> widths,
  ) {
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
      if (column < widths.length) {
        sheet.setColumnWidth(column, widths[column]);
      }
    }
  }
}

class ProductImportFormatException implements Exception {
  const ProductImportFormatException(this.message);

  final String message;

  @override
  String toString() => message;
}

class ProductImportIssue {
  const ProductImportIssue({this.sheet, this.row, required this.message});

  final String? sheet;
  final int? row;
  final String message;

  String get locationLabel {
    final buffer = StringBuffer();
    if (sheet != null && sheet!.isNotEmpty) buffer.write(sheet);
    if (row != null) {
      if (buffer.isNotEmpty) buffer.write(' baris ');
      buffer.write(row);
    }
    return buffer.toString();
  }
}

class ProductImportPreview {
  const ProductImportPreview({
    required this.fileName,
    required this.products,
    required this.issues,
    required this.totalRows,
    required this.variantCount,
    required this.wholesaleCount,
    required this.optionCount,
  });

  final String fileName;
  final List<Product> products;
  final List<ProductImportIssue> issues;
  final int totalRows;
  final int variantCount;
  final int wholesaleCount;
  final int optionCount;

  bool get hasValidProducts => products.isNotEmpty;
  bool get hasErrors => issues.isNotEmpty;
  int get errorCount => issues.length;
}

class ProductImportOutcome {
  const ProductImportOutcome({
    required this.processedCount,
    required this.variantCount,
    required this.wholesaleCount,
    required this.optionCount,
  });

  final int processedCount;
  final int variantCount;
  final int wholesaleCount;
  final int optionCount;
}

class ProductImportParser {
  const ProductImportParser._();

  static ProductImportPreview parseFile({
    required String fileName,
    required Uint8List bytes,
  }) {
    final lower = fileName.trim().toLowerCase();
    if (lower.endsWith('.xlsx')) {
      return parseXlsx(bytes: bytes, fileName: fileName);
    }
    if (lower.endsWith('.csv')) {
      final content = utf8.decode(bytes, allowMalformed: true);
      return parseCsv(content, fileName: fileName);
    }
    throw const ProductImportFormatException(
      'Format berkas tidak didukung. Gunakan berkas .xlsx atau .csv.',
    );
  }

  static ProductImportPreview parseCsv(
    String content, {
    String fileName = 'produk.csv',
  }) {
    final normalized = content.startsWith('\uFEFF')
        ? content.substring(1)
        : content;
    List<List<dynamic>> decoded;
    try {
      decoded = Csv().decode(normalized);
    } catch (_) {
      throw const ProductImportFormatException(
        'Berkas CSV tidak dapat dibaca.',
      );
    }
    final rawRows = <_RawRow>[];
    for (var i = 0; i < decoded.length; i++) {
      final values = decoded[i]
          .map((value) => value == null ? '' : value.toString())
          .toList(growable: false);
      var hasFormula = false;
      for (final value in values) {
        if (value.trimLeft().startsWith('=')) {
          hasFormula = true;
          break;
        }
      }
      rawRows.add(
        _RawRow(rowNumber: i + 1, values: values, hasFormula: hasFormula),
      );
    }
    final productTable = _parseTable(
      _RawSheet('product', rawRows),
      requiredHeaders: const ['name'],
    );
    return _parseProductTable(
      productTable: productTable,
      fileName: fileName,
      variantTable: null,
      wholesaleTable: null,
      optionTable: null,
    );
  }

  static ProductImportPreview parseXlsx({
    required Uint8List bytes,
    String fileName = 'produk.xlsx',
  }) {
    Excel excel;
    try {
      excel = Excel.decodeBytes(bytes);
    } catch (_) {
      throw const ProductImportFormatException(
        'Berkas XLSX tidak dapat dibaca atau rusak.',
      );
    }

    Sheet? findSheet(String name) {
      final target = name.toLowerCase();
      for (final entry in excel.tables.entries) {
        if (entry.key.toLowerCase() == target) return entry.value;
      }
      return null;
    }

    final productSheet = findSheet('product');
    if (productSheet == null) {
      throw const ProductImportFormatException(
        'Sheet "product" tidak ditemukan pada berkas XLSX.',
      );
    }

    final productTable = _parseTable(
      _fromExcelSheet('product', productSheet),
      requiredHeaders: const ['name'],
    );
    final variantSheet = findSheet('product_variant');
    final wholesaleSheet = findSheet('product_wholesale');
    final optionSheet = findSheet('product_option');

    return _parseProductTable(
      productTable: productTable,
      fileName: fileName,
      variantTable: variantSheet == null
          ? null
          : _parseTable(
              _fromExcelSheet('product_variant', variantSheet),
              requiredHeaders: const ['parent_sku', 'name'],
            ),
      wholesaleTable: wholesaleSheet == null
          ? null
          : _parseTable(
              _fromExcelSheet('product_wholesale', wholesaleSheet),
              requiredHeaders: const [
                'parent_sku',
                'minimum_qty',
                'sales_price',
              ],
            ),
      optionTable: optionSheet == null
          ? null
          : _parseTable(
              _fromExcelSheet('product_option', optionSheet),
              requiredHeaders: const ['parent_sku', 'name'],
            ),
    );
  }

  static _RawSheet _fromExcelSheet(String name, Sheet sheet) {
    final rows = <_RawRow>[];
    for (var r = 0; r < sheet.rows.length; r++) {
      final row = sheet.rows[r];
      final values = <String>[];
      var hasFormula = false;
      for (final data in row) {
        final value = data?.value;
        if (value == null) {
          values.add('');
          continue;
        }
        if (value is FormulaCellValue) {
          hasFormula = true;
          values.add('');
          continue;
        }
        if (value is BoolCellValue) {
          values.add(value.value ? 'true' : 'false');
          continue;
        }
        final text = value.toString();
        if (text.trimLeft().startsWith('=')) {
          hasFormula = true;
        }
        values.add(text);
      }
      rows.add(
        _RawRow(rowNumber: r + 1, values: values, hasFormula: hasFormula),
      );
    }
    return _RawSheet(name, rows);
  }

  static _ParsedTable _parseTable(
    _RawSheet sheet, {
    required List<String> requiredHeaders,
  }) {
    final headerIndex = sheet.rows.indexWhere(
      (row) => row.values.any((value) => value.trim().isNotEmpty),
    );
    if (headerIndex == -1) {
      throw ProductImportFormatException(
        'Sheet "${sheet.name}" kosong dan tidak memiliki header.',
      );
    }
    final headerRow = sheet.rows[headerIndex];
    if (headerRow.hasFormula) {
      throw ProductImportFormatException(
        'Sheet "${sheet.name}" mengandung formula pada baris header.',
      );
    }
    final headers = <String, int>{};
    for (var i = 0; i < headerRow.values.length; i++) {
      final key = headerRow.values[i].trim().toLowerCase();
      if (key.isEmpty) continue;
      headers.putIfAbsent(key, () => i);
    }
    for (final requiredHeader in requiredHeaders) {
      if (!headers.containsKey(requiredHeader)) {
        throw ProductImportFormatException(
          'Kolom "$requiredHeader" tidak ditemukan pada sheet '
          '"${sheet.name}".',
        );
      }
    }

    final dataRows = <_TableRow>[];
    for (var i = headerIndex + 1; i < sheet.rows.length; i++) {
      final raw = sheet.rows[i];
      if (raw.values.every((value) => value.trim().isEmpty)) continue;
      final cells = <String, String>{};
      for (final entry in headers.entries) {
        final index = entry.value;
        cells[entry.key] = index < raw.values.length
            ? raw.values[index].trim()
            : '';
      }
      dataRows.add(
        _TableRow(
          rowNumber: raw.rowNumber,
          cells: cells,
          hasFormula: raw.hasFormula,
        ),
      );
    }
    return _ParsedTable(
      name: sheet.name,
      headers: headers.keys.toSet(),
      rows: dataRows,
    );
  }

  static ProductImportPreview _parseProductTable({
    required _ParsedTable productTable,
    required String fileName,
    required _ParsedTable? variantTable,
    required _ParsedTable? wholesaleTable,
    required _ParsedTable? optionTable,
  }) {
    final issues = <ProductImportIssue>[];
    final products = <Product>[];
    final productIndexBySku = <String, int>{};
    final productIndexByName = <String, int>{};
    for (final row in productTable.rows) {
      if (row.hasFormula) {
        issues.add(
          ProductImportIssue(
            sheet: productTable.name,
            row: row.rowNumber,
            message: 'Formula tidak diperbolehkan pada berkas impor.',
          ),
        );
        continue;
      }

      final rowErrors = <String>[];
      final name = row.cell('name');
      if (name.isEmpty) {
        rowErrors.add('Nama produk wajib diisi.');
      } else if (name.length > 40) {
        rowErrors.add('Nama produk maksimal 40 karakter.');
      }

      final sku = row.cell('sku');
      final barcode = row.cell('barcode');
      final rawCategory = row.cell('category');
      final category = rawCategory.isEmpty ? 'Tanpa Kategori' : rawCategory;
      final rawUnit = row.cell('unit');
      final unit = rawUnit.isEmpty ? 'pcs' : rawUnit;

      final price = _parseMoney(row.cell('sales_price'));
      if (price == null) {
        rowErrors.add('Harga jual tidak valid: "${row.cell('sales_price')}".');
      }
      final cost = _parseMoney(row.cell('product_cost'));
      if (cost == null) {
        rowErrors.add(
          'Harga modal tidak valid: "${row.cell('product_cost')}".',
        );
      }
      final stock = _parseNumber(row.cell('stock'));
      if (stock == null) {
        rowErrors.add('Stok tidak valid: "${row.cell('stock')}".');
      }
      final warningLimit = _parseMoney(row.cell('warning_limit'));
      if (warningLimit == null) {
        rowErrors.add(
          'Batas peringatan stok tidak valid: '
          '"${row.cell('warning_limit')}".',
        );
      }
      final featured = _parseYesNo(row.cell('featured'));
      if (featured == null) {
        rowErrors.add(
          'Nilai featured harus yes/no: "${row.cell('featured')}".',
        );
      }
      final unlimited = _parseYesNo(row.cell('unlimited'));
      if (unlimited == null) {
        rowErrors.add(
          'Nilai unlimited harus yes/no: "${row.cell('unlimited')}".',
        );
      }

      if (sku.isNotEmpty && productIndexBySku.containsKey(sku.toLowerCase())) {
        rowErrors.add('SKU "$sku" duplikat di dalam berkas.');
      }
      if (sku.isEmpty && productIndexByName.containsKey(name.toLowerCase())) {
        rowErrors.add('Nama produk tanpa SKU duplikat di dalam berkas.');
      }

      if (rowErrors.isNotEmpty) {
        issues.add(
          ProductImportIssue(
            sheet: productTable.name,
            row: row.rowNumber,
            message: rowErrors.join(' '),
          ),
        );
        continue;
      }

      final product = Product(
        id: _uuid.v4(),
        name: name,
        sku: sku,
        barcode: barcode,
        category: category,
        price: price!,
        costPrice: cost!,
        stock: stock!,
        warningLimit: warningLimit!,
        unit: unit,
        isFeatured: featured!,
        trackStock: !unlimited!,
        imageKey: row.cell('image').isEmpty ? null : row.cell('image'),
      );
      final index = products.length;
      products.add(product);
      if (sku.isNotEmpty) productIndexBySku[sku.toLowerCase()] = index;
      if (sku.isEmpty) productIndexByName[name.toLowerCase()] = index;
    }

    if (productTable.rows.isEmpty) {
      issues.add(
        ProductImportIssue(
          sheet: productTable.name,
          message: 'Tidak ada data produk pada berkas.',
        ),
      );
    }

    final variantsByProduct = <int, List<ProductVariant>>{};
    final wholesalesByProduct = <int, List<ProductWholesale>>{};
    final optionsByProduct = <int, List<ProductOption>>{};
    final variantSkus = <String>{};
    var variantCount = 0;
    var wholesaleCount = 0;
    var optionCount = 0;

    if (variantTable != null) {
      for (final row in variantTable.rows) {
        if (row.hasFormula) {
          issues.add(
            ProductImportIssue(
              sheet: variantTable.name,
              row: row.rowNumber,
              message: 'Formula tidak diperbolehkan pada berkas impor.',
            ),
          );
          continue;
        }
        final rowErrors = <String>[];
        final parentSku = row.cell('parent_sku');
        final parentIndex = productIndexBySku[parentSku.toLowerCase()];
        if (parentSku.isEmpty) {
          rowErrors.add('parent_sku wajib diisi.');
        } else if (parentIndex == null) {
          rowErrors.add('Produk dengan SKU "$parentSku" tidak ditemukan.');
        }
        final name = row.cell('name');
        if (name.isEmpty) {
          rowErrors.add('Nama varian wajib diisi.');
        } else if (name.length > 40) {
          rowErrors.add('Nama varian maksimal 40 karakter.');
        }
        final sku = row.cell('sku');
        if (sku.isNotEmpty && !variantSkus.add(sku.toLowerCase())) {
          rowErrors.add('SKU varian "$sku" duplikat di dalam berkas.');
        }
        final price = _parseMoney(row.cell('sales_price'));
        if (price == null) {
          rowErrors.add(
            'Harga jual varian tidak valid: "${row.cell('sales_price')}".',
          );
        }
        final cost = _parseMoney(row.cell('product_cost'));
        if (cost == null) {
          rowErrors.add(
            'Harga modal varian tidak valid: '
            '"${row.cell('product_cost')}".',
          );
        }
        final stock = _parseNumber(row.cell('stock'));
        if (stock == null) {
          rowErrors.add('Stok varian tidak valid: "${row.cell('stock')}".');
        }
        final warningLimit = _parseMoney(row.cell('warning_limit'));
        if (warningLimit == null) {
          rowErrors.add(
            'Batas peringatan stok varian tidak valid: '
            '"${row.cell('warning_limit')}".',
          );
        }
        final unlimited = _parseYesNo(row.cell('unlimited'));
        if (unlimited == null) {
          rowErrors.add(
            'Nilai unlimited varian harus yes/no: '
            '"${row.cell('unlimited')}".',
          );
        }
        if (rowErrors.isNotEmpty) {
          issues.add(
            ProductImportIssue(
              sheet: variantTable.name,
              row: row.rowNumber,
              message: rowErrors.join(' '),
            ),
          );
          continue;
        }
        final rawUnit = row.cell('unit');
        variantsByProduct
            .putIfAbsent(parentIndex!, () => [])
            .add(
              ProductVariant(
                id: _uuid.v4(),
                name: name,
                sku: sku,
                barcode: row.cell('barcode'),
                price: price!,
                costPrice: cost!,
                stock: stock!,
                warningLimit: warningLimit!,
                unit: rawUnit.isEmpty ? 'pcs' : rawUnit,
                trackStock: !unlimited!,
                imageKey: row.cell('image').isEmpty ? null : row.cell('image'),
              ),
            );
        variantCount++;
      }
    }

    if (wholesaleTable != null) {
      for (final row in wholesaleTable.rows) {
        if (row.hasFormula) {
          issues.add(
            ProductImportIssue(
              sheet: wholesaleTable.name,
              row: row.rowNumber,
              message: 'Formula tidak diperbolehkan pada berkas impor.',
            ),
          );
          continue;
        }
        final rowErrors = <String>[];
        final parentSku = row.cell('parent_sku');
        final parentIndex = productIndexBySku[parentSku.toLowerCase()];
        if (parentSku.isEmpty) {
          rowErrors.add('parent_sku wajib diisi.');
        } else if (parentIndex == null) {
          rowErrors.add('Produk dengan SKU "$parentSku" tidak ditemukan.');
        }
        final minimumQty = _parseNumber(row.cell('minimum_qty'));
        if (minimumQty == null || minimumQty <= 0) {
          rowErrors.add(
            'minimum_qty harus angka lebih dari 0: '
            '"${row.cell('minimum_qty')}".',
          );
        }
        final price = _parseMoney(row.cell('sales_price'));
        if (price == null) {
          rowErrors.add(
            'Harga grosir tidak valid: "${row.cell('sales_price')}".',
          );
        }
        if (rowErrors.isNotEmpty) {
          issues.add(
            ProductImportIssue(
              sheet: wholesaleTable.name,
              row: row.rowNumber,
              message: rowErrors.join(' '),
            ),
          );
          continue;
        }
        wholesalesByProduct
            .putIfAbsent(parentIndex!, () => [])
            .add(
              ProductWholesale(
                id: _uuid.v4(),
                minimumQty: minimumQty!,
                price: price!,
              ),
            );
        wholesaleCount++;
      }
    }

    if (optionTable != null) {
      for (final row in optionTable.rows) {
        if (row.hasFormula) {
          issues.add(
            ProductImportIssue(
              sheet: optionTable.name,
              row: row.rowNumber,
              message: 'Formula tidak diperbolehkan pada berkas impor.',
            ),
          );
          continue;
        }
        final rowErrors = <String>[];
        final parentSku = row.cell('parent_sku');
        final parentIndex = productIndexBySku[parentSku.toLowerCase()];
        if (parentSku.isEmpty) {
          rowErrors.add('parent_sku wajib diisi.');
        } else if (parentIndex == null) {
          rowErrors.add('Produk dengan SKU "$parentSku" tidak ditemukan.');
        }
        final title = row.cell('title');
        final name = row.cell('name');
        if (name.isEmpty) rowErrors.add('Nama pilihan wajib diisi.');
        final price = _parseMoney(row.cell('sales_price'));
        if (price == null) {
          rowErrors.add(
            'Harga tambahan pilihan tidak valid: '
            '"${row.cell('sales_price')}".',
          );
        }
        final cost = _parseMoney(row.cell('product_cost'));
        if (cost == null) {
          rowErrors.add(
            'Harga modal pilihan tidak valid: '
            '"${row.cell('product_cost')}".',
          );
        }
        if (rowErrors.isNotEmpty) {
          issues.add(
            ProductImportIssue(
              sheet: optionTable.name,
              row: row.rowNumber,
              message: rowErrors.join(' '),
            ),
          );
          continue;
        }
        optionsByProduct
            .putIfAbsent(parentIndex!, () => [])
            .add(
              ProductOption(
                id: _uuid.v4(),
                name: name,
                title: title.isEmpty ? 'Pilihan' : title,
                extraPrice: price!,
                costPrice: cost!,
              ),
            );
        optionCount++;
      }
    }

    for (var i = 0; i < products.length; i++) {
      final variants = variantsByProduct[i] ?? const <ProductVariant>[];
      final wholesales = wholesalesByProduct[i] ?? const <ProductWholesale>[];
      final options = optionsByProduct[i] ?? const <ProductOption>[];
      products[i] = products[i].copyWith(
        variants: variants,
        wholesales: wholesales,
        options: options,
        hasVariants: variants.isNotEmpty,
        wholesaleEnabled: wholesales.isNotEmpty,
      );
    }

    return ProductImportPreview(
      fileName: fileName,
      products: products,
      issues: issues,
      totalRows: productTable.rows.length,
      variantCount: variantCount,
      wholesaleCount: wholesaleCount,
      optionCount: optionCount,
    );
  }

  static String _normalizeNumber(String raw) {
    return raw.trim().replaceAll(RegExp(r'\s+'), '');
  }

  static int? _parseMoney(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return 0;
    var cleaned = _normalizeNumber(trimmed);
    cleaned = cleaned.replaceFirst(
      RegExp(r'^(rp\.?|idr)', caseSensitive: false),
      '',
    );
    cleaned = cleaned.replaceAll('_', '');
    if (cleaned.isEmpty) return null;
    if (!RegExp(r'^-?[0-9.,]+$').hasMatch(cleaned)) return null;
    final hasComma = cleaned.contains(',');
    final hasDot = cleaned.contains('.');
    if (hasComma && hasDot) {
      if (cleaned.lastIndexOf(',') > cleaned.lastIndexOf('.')) {
        cleaned = cleaned.replaceAll('.', '').replaceAll(',', '.');
      } else {
        cleaned = cleaned.replaceAll(',', '');
      }
    } else if (hasComma) {
      cleaned = cleaned.replaceAll(',', '');
    }
    final value = double.tryParse(cleaned);
    if (value == null || value.isNaN || value.isInfinite || value < 0) {
      return null;
    }
    return value.round();
  }

  static double? _parseNumber(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return 0;
    var cleaned = _normalizeNumber(trimmed);
    if (cleaned.isEmpty) return null;
    if (!RegExp(r'^-?[0-9.,]+$').hasMatch(cleaned)) return null;
    final hasComma = cleaned.contains(',');
    final hasDot = cleaned.contains('.');
    if (hasComma && hasDot) {
      if (cleaned.lastIndexOf(',') > cleaned.lastIndexOf('.')) {
        cleaned = cleaned.replaceAll('.', '').replaceAll(',', '.');
      } else {
        cleaned = cleaned.replaceAll(',', '');
      }
    } else if (hasComma) {
      cleaned = cleaned.replaceAll(',', '.');
    }
    final value = double.tryParse(cleaned);
    if (value == null || value.isNaN || value.isInfinite) return null;
    return value;
  }

  static bool? _parseYesNo(String raw) {
    final value = raw.trim().toLowerCase();
    if (value.isEmpty) return false;
    if (const ['yes', 'y', 'true', '1', 'ya'].contains(value)) return true;
    if (const ['no', 'n', 'false', '0', 'tidak'].contains(value)) return false;
    return null;
  }
}

class _RawRow {
  const _RawRow({
    required this.rowNumber,
    required this.values,
    required this.hasFormula,
  });

  final int rowNumber;
  final List<String> values;
  final bool hasFormula;
}

class _RawSheet {
  const _RawSheet(this.name, this.rows);

  final String name;
  final List<_RawRow> rows;
}

class _TableRow {
  const _TableRow({
    required this.rowNumber,
    required this.cells,
    required this.hasFormula,
  });

  final int rowNumber;
  final Map<String, String> cells;
  final bool hasFormula;

  String cell(String key) => cells[key] ?? '';
}

class _ParsedTable {
  const _ParsedTable({
    required this.name,
    required this.headers,
    required this.rows,
  });

  final String name;
  final Set<String> headers;
  final List<_TableRow> rows;
}
