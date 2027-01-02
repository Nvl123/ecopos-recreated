import 'package:csv/csv.dart';
import 'package:drift/native.dart';
import 'package:eco_pos/data/import/product_import_handler.dart';
import 'package:eco_pos/data/local/app_database.dart';
import 'package:eco_pos/data/repositories/repositories.dart';
import 'package:eco_pos/data/sync/sync_outbox_mapper.dart';
import 'package:eco_pos/domain/product_import.dart';
import 'package:eco_pos/models.dart';
import 'package:eco_pos/screens/import_screen.dart';
import 'package:eco_pos/state.dart';
import 'package:eco_pos/theme.dart';
import 'package:excel/excel.dart';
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

List<String> _rowValues(Sheet sheet, int rowIndex) {
  final row = sheet.rows[rowIndex];
  return row
      .map((data) {
        final value = data?.value;
        return value?.toString() ?? '';
      })
      .toList(growable: false);
}

class _FakeImportHandler implements ProductImportHandler {
  PickedProductImportFile? nextFile;
  final List<ProductImportTemplateFile> deliveredTemplates = [];

  @override
  Future<PickedProductImportFile?> pickFile() async => nextFile;

  @override
  Future<void> deliverTemplate(
    ProductImportTemplateFile template, {
    Rect? sharePositionOrigin,
  }) async {
    deliveredTemplates.add(template);
  }

  @override
  void dispose() {}
}

Future<void> _pumpImportScreen(
  WidgetTester tester, {
  required EcoState state,
  required ProductImportHandler handler,
}) async {
  tester.view.physicalSize = const Size(360, 720);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    EcoScope(
      state: state,
      child: MaterialApp(
        theme: buildEcoTheme(),
        home: ImportScreen(handler: handler),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(_loadFonts);

  group('ProductImportTemplate', () {
    test('menghasilkan XLSX 4 sheet dengan header sesuai format', () {
      final template = ProductImportTemplate.build();
      expect(template.fileName, endsWith('.xlsx'));
      expect(template.bytes.take(4).toList(), [0x50, 0x4b, 0x03, 0x04]);

      final decoded = Excel.decodeBytes(template.bytes);
      expect(
        decoded.tables.keys,
        containsAll([
          'product',
          'product_variant',
          'product_wholesale',
          'product_option',
        ]),
      );
      expect(decoded.tables.keys, hasLength(4));
      expect(
        _rowValues(decoded.tables['product']!, 0),
        ProductImportTemplate.productHeaders,
      );
      expect(
        _rowValues(decoded.tables['product_variant']!, 0),
        ProductImportTemplate.variantHeaders,
      );
      expect(
        _rowValues(decoded.tables['product_wholesale']!, 0),
        ProductImportTemplate.wholesaleHeaders,
      );
      expect(
        _rowValues(decoded.tables['product_option']!, 0),
        ProductImportTemplate.optionHeaders,
      );
      expect(decoded.tables['product']!.maxRows, 1);
    });
  });

  group('ProductImportParser CSV', () {
    test(
      'mendukung harga ribuan/desimal, SKU kosong, dan melaporkan error',
      () {
        final content = Csv().encode([
          ProductImportTemplate.productHeaders,
          [
            'Kopi "Spesial"',
            '',
            '',
            '',
            '1,500',
            '19.99',
            '0',
            '2',
            '',
            'yes',
            'yes',
            '',
          ],
          [
            'Rokok Dus',
            'SKU-2',
            '899123',
            'rokok',
            '118,000',
            '5,000',
            '10',
            '2',
            'dus',
            'no',
            'no',
            '',
          ],
          ['Harga Rusak', 'SKU-3', '', '', 'seribu', '1000', '1', '0', 'pcs'],
          ['Produk Formula', 'SKU-4', '', '', '=1000+500', '1000', '1', '0'],
        ]);

        final preview = ProductImportParser.parseCsv(
          content,
          fileName: 'produk.csv',
        );

        expect(preview.products, hasLength(2));
        expect(preview.issues, hasLength(2));
        expect(preview.totalRows, 4);

        final first = preview.products[0];
        expect(first.name, 'Kopi "Spesial"');
        expect(first.sku, isEmpty);
        expect(first.category, 'Tanpa Kategori');
        expect(first.unit, 'pcs');
        expect(first.price, 1500);
        expect(first.costPrice, 20);
        expect(first.warningLimit, 2);
        expect(first.isFeatured, isTrue);
        expect(first.trackStock, isFalse);

        final second = preview.products[1];
        expect(second.sku, 'SKU-2');
        expect(second.barcode, '899123');
        expect(second.category, 'rokok');
        expect(second.unit, 'dus');
        expect(second.price, 118000);
        expect(second.costPrice, 5000);
        expect(second.stock, 10);
        expect(second.warningLimit, 2);
        expect(second.isFeatured, isFalse);
        expect(second.trackStock, isTrue);

        expect(preview.issues[0].row, 4);
        expect(preview.issues[0].message, contains('Harga jual tidak valid'));
        expect(preview.issues[1].row, 5);
        expect(preview.issues[1].message, contains('Formula'));
      },
    );

    test('menolak header tanpa kolom name dan SKU duplikat', () {
      expect(
        () => ProductImportParser.parseCsv('sku,price\nA,1000'),
        throwsA(isA<ProductImportFormatException>()),
      );

      final content = Csv().encode([
        ProductImportTemplate.productHeaders,
        ['Produk A', 'DUP', '', '', '1000', '500', '1', '0', 'pcs'],
        ['Produk B', 'DUP', '', '', '2000', '500', '1', '0', 'pcs'],
      ]);
      final preview = ProductImportParser.parseCsv(content);
      expect(preview.products, hasLength(1));
      expect(preview.issues.single.row, 3);
      expect(preview.issues.single.message, contains('duplikat'));
    });
  });

  group('ProductImportParser XLSX', () {
    Uint8List buildWorkbook({
      bool addFormulas = false,
      bool includeProductSheet = true,
    }) {
      final excel = Excel.createExcel();
      final defaultSheet = excel.getDefaultSheet();
      if (defaultSheet != null) {
        excel.rename(defaultSheet, includeProductSheet ? 'product' : 'lain');
      }
      if (includeProductSheet) {
        final product = excel['product'];
        product.appendRow(
          ProductImportTemplate.productHeaders
              .map(TextCellValue.new)
              .toList(growable: false),
        );
        product.appendRow([
          TextCellValue('Produk Utama'),
          TextCellValue('P-001'),
          TextCellValue(''),
          TextCellValue('Minuman'),
          TextCellValue('15000'),
          TextCellValue('10000'),
          TextCellValue('8'),
          TextCellValue('2'),
          TextCellValue('pcs'),
          TextCellValue('no'),
          TextCellValue('no'),
          TextCellValue(''),
        ]);
        if (addFormulas) {
          product.appendRow([
            TextCellValue('Produk Formula'),
            TextCellValue('P-002'),
            TextCellValue(''),
            TextCellValue('Minuman'),
            IntCellValue(5000),
            IntCellValue(4000),
            IntCellValue(1),
            IntCellValue(0),
            TextCellValue('pcs'),
            TextCellValue('no'),
            TextCellValue('no'),
            TextCellValue(''),
          ]);
          product
              .cell(CellIndex.indexByColumnRow(columnIndex: 4, rowIndex: 2))
              .setFormula('=5000+1000');
        }

        final variant = excel['product_variant'];
        variant.appendRow(
          ProductImportTemplate.variantHeaders
              .map(TextCellValue.new)
              .toList(growable: false),
        );
        variant.appendRow([
          TextCellValue('P-001'),
          TextCellValue('Large'),
          TextCellValue('P-001-L'),
          TextCellValue(''),
          TextCellValue('20000'),
          TextCellValue('13000'),
          TextCellValue('4'),
          TextCellValue('1'),
          TextCellValue('pcs'),
          TextCellValue('no'),
          TextCellValue(''),
        ]);

        final wholesale = excel['product_wholesale'];
        wholesale.appendRow(
          ProductImportTemplate.wholesaleHeaders
              .map(TextCellValue.new)
              .toList(growable: false),
        );
        wholesale.appendRow([
          TextCellValue('P-001'),
          TextCellValue('3'),
          TextCellValue('12000'),
        ]);

        final option = excel['product_option'];
        option.appendRow(
          ProductImportTemplate.optionHeaders
              .map(TextCellValue.new)
              .toList(growable: false),
        );
        option.appendRow([
          TextCellValue('P-001'),
          TextCellValue('Tambahan'),
          TextCellValue('Extra Es'),
          TextCellValue('1000'),
          TextCellValue('500'),
        ]);
      }
      return Uint8List.fromList(excel.encode()!);
    }

    test('membaca 4 sheet lengkap beserta varian, grosir, dan pilihan', () {
      final preview = ProductImportParser.parseXlsx(
        bytes: buildWorkbook(),
        fileName: 'produk.xlsx',
      );

      expect(preview.issues, isEmpty);
      expect(preview.products, hasLength(1));
      expect(preview.variantCount, 1);
      expect(preview.wholesaleCount, 1);
      expect(preview.optionCount, 1);

      final product = preview.products.single;
      expect(product.name, 'Produk Utama');
      expect(product.sku, 'P-001');
      expect(product.category, 'Minuman');
      expect(product.price, 15000);
      expect(product.costPrice, 10000);
      expect(product.stock, 8);
      expect(product.trackStock, isTrue);
      expect(product.hasVariants, isTrue);
      expect(product.wholesaleEnabled, isTrue);

      final variant = product.variants.single;
      expect(variant.name, 'Large');
      expect(variant.sku, 'P-001-L');
      expect(variant.price, 20000);
      expect(variant.costPrice, 13000);
      expect(variant.stock, 4);
      expect(variant.warningLimit, 1);

      final wholesale = product.wholesales.single;
      expect(wholesale.minimumQty, 3);
      expect(wholesale.price, 12000);

      final option = product.options.single;
      expect(option.title, 'Tambahan');
      expect(option.name, 'Extra Es');
      expect(option.extraPrice, 1000);
      expect(option.costPrice, 500);
    });

    test('menolak formula dan sheet product yang hilang', () {
      final preview = ProductImportParser.parseXlsx(
        bytes: buildWorkbook(addFormulas: true),
      );
      expect(preview.products, hasLength(1));
      expect(preview.issues, hasLength(1));
      expect(preview.issues.single.sheet, 'product');
      expect(preview.issues.single.row, 3);
      expect(preview.issues.single.message, contains('Formula'));

      expect(
        () => ProductImportParser.parseXlsx(
          bytes: buildWorkbook(includeProductSheet: false),
        ),
        throwsA(isA<ProductImportFormatException>()),
      );
    });
  });

  group('EcoState.importProducts', () {
    test(
      'menyimpan produk + relasi ke SQLite dan memperluas sinkronisasi',
      () async {
        final db = AppDatabase.forTesting(NativeDatabase.memory());
        addTearDown(db.close);
        final repos = EcoRepositories(db);
        final state = EcoState(repositories: repos);
        addTearDown(state.dispose);
        await state.initialize(seedDemoData: false);

        final product = Product(
          id: 'imp-p1',
          name: 'Produk Impor',
          sku: 'IMP-1',
          category: 'rokok',
          price: 15000,
          costPrice: 10000,
          stock: 5,
          warningLimit: 2,
          unit: 'Kw',
          trackStock: true,
          hasVariants: true,
          wholesaleEnabled: true,
          variants: const [
            ProductVariant(
              id: 'imp-v1',
              name: 'Besar',
              sku: 'IMP-1-B',
              price: 20000,
              costPrice: 12000,
              stock: 3,
              warningLimit: 1,
              unit: 'Wals',
              trackStock: true,
            ),
          ],
          wholesales: const [
            ProductWholesale(id: 'imp-w1', minimumQty: 3, price: 13000),
          ],
          options: const [
            ProductOption(
              id: 'imp-o1',
              name: 'Extra Es',
              title: 'Tambahan',
              extraPrice: 1000,
              costPrice: 500,
            ),
          ],
        );

        final outcome = await state.importProducts([product]);
        expect(outcome.processedCount, 1);
        expect(outcome.variantCount, 1);
        expect(outcome.wholesaleCount, 1);
        expect(outcome.optionCount, 1);

        expect(state.products, hasLength(1));
        final saved = state.products.single;
        expect(saved.sku, 'IMP-1');
        expect(saved.category, 'rokok');
        expect(saved.unit, 'Kw');
        expect(saved.variants.single.name, 'Besar');
        expect(saved.variants.single.unit, 'Wals');
        expect(saved.wholesales.single.price, 13000);
        expect(saved.options.single.extraPrice, 1000);
        expect(await repos.categories.findByName('rokok'), isNotNull);
        expect(await repos.units.findByName('Kw'), isNotNull);
        expect(await repos.units.findByName('Wals'), isNotNull);

        // Outbox berisi produk + unit baru; produk diperluas menjadi seluruh
        // relasi anak saat push ke D1.
        final outbox = await db.select(db.syncOutbox).get();
        expect(
          outbox.where((row) => row.entityType == 'products'),
          hasLength(1),
        );
        expect(outbox.where((row) => row.entityType == 'units'), hasLength(2));
        final productOutbox = outbox.firstWhere(
          (row) => row.entityType == 'products',
        );
        final expansion = await SyncOutboxMapper.expandOutboxRow(
          db,
          productOutbox,
          deviceId: 'test-device',
        );
        final entityTypes = expansion.ops.map((op) => op.entityType).toSet();
        expect(
          entityTypes,
          containsAll([
            'categories',
            'products',
            'product_variants',
            'product_wholesales',
            'product_options',
          ]),
        );

        // Impor ulang memperbarui produk yang sama tanpa duplikasi.
        final secondOutcome = await state.importProducts([product]);
        expect(secondOutcome.processedCount, 1);
        expect(state.products, hasLength(1));
        expect(state.products.single.variants, hasLength(1));
        expect(await repos.products.count(), 1);
      },
    );

    test(
      'fallback in-memory menggabungkan kategori, satuan, dan produk',
      () async {
        final state = EcoState();
        addTearDown(state.dispose);
        final initialCount = state.products.length;

        final outcome = await state.importProducts([
          Product(
            id: 'mem-1',
            name: 'Produk Memori',
            sku: 'MEM-1',
            category: 'Kategori Baru',
            price: 5000,
            stock: 2,
            unit: 'pack',
            trackStock: true,
            variants: const [
              ProductVariant(
                id: 'mem-v1',
                name: 'Varian',
                price: 6000,
                unit: 'pack',
              ),
            ],
          ),
        ]);

        expect(outcome.processedCount, 1);
        expect(state.products.length, initialCount + 1);
        expect(state.products.first.name, 'Produk Memori');
        expect(
          state.categoryItems.any(
            (category) => category.name == 'Kategori Baru',
          ),
          isTrue,
        );
        expect(state.units.any((unit) => unit.name == 'pack'), isTrue);

        await state.importProducts([
          Product(
            id: 'mem-different-id',
            name: 'Produk Memori Diubah',
            sku: 'MEM-1',
            category: 'Kategori Baru',
            price: 7000,
            unit: 'pack',
          ),
        ]);
        expect(state.products.length, initialCount + 1);
        final updated = state.products.firstWhere(
          (product) => product.sku == 'MEM-1',
        );
        expect(updated.id, 'mem-1');
        expect(updated.price, 7000);
      },
    );
  });

  group('ImportScreen', () {
    testWidgets('preview CSV valid/error lalu impor ke state', (tester) async {
      final state = EcoState();
      addTearDown(state.dispose);
      final handler = _FakeImportHandler()
        ..nextFile = PickedProductImportFile(
          name: 'produk_toko.csv',
          bytes: Uint8List.fromList(
            Csv().encode([
              ProductImportTemplate.productHeaders,
              [
                'Produk Valid',
                'VL-1',
                '',
                'Minuman',
                '15000',
                '10000',
                '5',
                '1',
                'pcs',
                'no',
                'no',
                '',
              ],
              ['Produk Error', 'ER-1', '', '', 'salah', '1000', '1', '0'],
            ]).codeUnits,
          ),
        );

      await _pumpImportScreen(tester, state: state, handler: handler);
      expect(find.text('Tidak ada'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('import-pick-button')));
      await tester.pumpAndSettle();

      expect(find.text('produk_toko.csv'), findsWidgets);
      expect(find.text('1 produk valid · 1 error'), findsOneWidget);
      expect(find.textContaining('Harga jual tidak valid'), findsOneWidget);
      expect(find.text('Produk Valid'), findsOneWidget);
      expect(find.text('Rp15.000'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('import-submit-button')));
      await tester.pumpAndSettle();
      expect(find.text('Impor Produk'), findsWidgets);
      await tester.tap(find.text('Impor'));
      await tester.pumpAndSettle();

      expect(find.textContaining('Impor selesai'), findsOneWidget);
      expect(state.products.any((p) => p.sku == 'VL-1'), isTrue);
      expect(state.products.any((p) => p.sku == 'ER-1'), isFalse);
    });

    testWidgets('UNDUH CONTOH membagikan template XLSX 4 sheet', (
      tester,
    ) async {
      final state = EcoState();
      addTearDown(state.dispose);
      final handler = _FakeImportHandler();
      await _pumpImportScreen(tester, state: state, handler: handler);

      await tester.tap(find.byKey(const ValueKey('import-template-button')));
      await tester.pumpAndSettle();

      expect(handler.deliveredTemplates, hasLength(1));
      final template = handler.deliveredTemplates.single;
      final decoded = Excel.decodeBytes(template.bytes);
      expect(
        decoded.tables.keys,
        containsAll([
          'product',
          'product_variant',
          'product_wholesale',
          'product_option',
        ]),
      );
      expect(find.text('Template Impor'), findsOneWidget);
      await tester.tap(find.text('Mengerti'));
      await tester.pumpAndSettle();
    });

    testWidgets('menampilkan error format berkas yang tidak dapat dibaca', (
      tester,
    ) async {
      final state = EcoState();
      addTearDown(state.dispose);
      final handler = _FakeImportHandler()
        ..nextFile = PickedProductImportFile(
          name: 'rusak.xlsx',
          bytes: Uint8List.fromList([1, 2, 3, 4]),
        );
      await _pumpImportScreen(tester, state: state, handler: handler);

      await tester.tap(find.byKey(const ValueKey('import-pick-button')));
      await tester.pumpAndSettle();

      expect(find.text('Gagal Membaca Berkas'), findsOneWidget);
      expect(find.textContaining('tidak dapat dibaca'), findsWidgets);
      await tester.tap(find.text('Mengerti'));
      await tester.pumpAndSettle();
      expect(find.text('Berkas Tidak Valid'), findsOneWidget);

      handler.nextFile = PickedProductImportFile(
        name: 'produk.pdf',
        bytes: Uint8List.fromList([1, 2, 3]),
      );
      await tester.tap(find.text('DATA'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('import-pick-button')));
      await tester.pumpAndSettle();
      expect(find.textContaining('tidak didukung'), findsWidgets);
      await tester.tap(find.text('Mengerti'));
      await tester.pumpAndSettle();
    });
  });
}
