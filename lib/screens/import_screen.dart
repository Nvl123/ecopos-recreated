import 'package:flutter/material.dart';

import '../data/import/product_import_handler.dart';
import '../domain/product_import.dart';
import '../models.dart';
import '../state.dart';
import '../theme.dart';
import '../utils/format.dart';
import '../widgets/common.dart';

/// Impor Produk screen with DATA and PRODUK tabs.
class ImportScreen extends StatefulWidget {
  const ImportScreen({super.key, this.handler});

  /// Optional handler override used by tests; defaults to the device handler.
  final ProductImportHandler? handler;

  @override
  State<ImportScreen> createState() => _ImportScreenState();
}

class _ImportScreenState extends State<ImportScreen> {
  int _tab = 0;
  String? _fileName;
  String? _parseError;
  ProductImportPreview? _preview;
  ProductImportOutcome? _outcome;
  bool _imported = false;
  bool _busy = false;
  late final ProductImportHandler _handler;
  late final bool _ownsHandler;

  @override
  void initState() {
    super.initState();
    _ownsHandler = widget.handler == null;
    _handler = widget.handler ?? DeviceProductImportHandler();
  }

  @override
  void dispose() {
    if (_ownsHandler) {
      _handler.dispose();
    }
    super.dispose();
  }

  Rect? _shareOrigin() {
    final renderObject = context.findRenderObject();
    if (renderObject is RenderBox && renderObject.hasSize) {
      return renderObject.localToGlobal(Offset.zero) & renderObject.size;
    }
    return null;
  }

  Future<void> _downloadTemplate() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final template = ProductImportTemplate.build();
      await _handler.deliverTemplate(
        template,
        sharePositionOrigin: _shareOrigin(),
      );
      if (!mounted) return;
      await showEcoInfoDialog(
        context,
        title: 'Template Impor',
        message:
            'Template ${template.fileName} berhasil disiapkan. '
            'Berkas berisi 4 sheet: product, product_variant, '
            'product_wholesale, dan product_option.',
      );
    } catch (_) {
      if (!mounted) return;
      await showEcoInfoDialog(
        context,
        title: 'Unduh Contoh Gagal',
        message: 'Template impor tidak dapat dibuat. Coba lagi.',
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _pickFile() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final picked = await _handler.pickFile();
      if (!mounted) return;
      if (picked == null) return;

      ProductImportPreview preview;
      try {
        preview = ProductImportParser.parseFile(
          fileName: picked.name,
          bytes: picked.bytes,
        );
      } on ProductImportFormatException catch (error) {
        setState(() {
          _fileName = picked.name;
          _parseError = error.message;
          _preview = null;
          _outcome = null;
          _imported = false;
          _tab = 1;
        });
        await showEcoInfoDialog(
          context,
          title: 'Gagal Membaca Berkas',
          message: error.message,
        );
        return;
      }

      setState(() {
        _fileName = picked.name;
        _parseError = null;
        _preview = preview;
        _outcome = null;
        _imported = false;
        _tab = 1;
      });
      if (!mounted) return;
      if (preview.hasValidProducts) {
        showEcoSnack(
          context,
          '${preview.products.length} produk valid siap diperiksa',
        );
      } else {
        await showEcoInfoDialog(
          context,
          title: 'Tidak Ada Produk Valid',
          message:
              'Berkas ${picked.name} tidak memiliki baris produk yang valid. '
              'Periksa daftar error pada tab PRODUK.',
        );
      }
    } catch (_) {
      if (!mounted) return;
      await showEcoInfoDialog(
        context,
        title: 'Gagal Membuka Berkas',
        message: 'Berkas tidak dapat dibaca. Coba lagi.',
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _runImport() async {
    final preview = _preview;
    if (preview == null || !preview.hasValidProducts || _busy) return;
    final ok = await showEcoConfirmDialog(
      context,
      title: 'Impor Produk',
      message:
          'Impor ${preview.products.length} produk valid dari $_fileName? '
          'Produk dengan SKU yang sama akan diperbarui.',
      confirmLabel: 'Impor',
    );
    if (ok != true || !mounted) return;

    final state = EcoScope.read(context);
    setState(() => _busy = true);
    try {
      final outcome = await state.importProducts(preview.products);
      if (!mounted) return;
      setState(() {
        _imported = true;
        _outcome = outcome;
        _tab = 1;
      });
      showEcoSnack(context, 'Produk dari $_fileName berhasil diimpor');
    } catch (_) {
      if (!mounted) return;
      await showEcoInfoDialog(
        context,
        title: 'Impor Gagal',
        message: 'Produk gagal disimpan ke database. Coba lagi.',
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = EcoScope.of(context);
    return EcoScaffold(
      header: ColoredBox(
        color: EcoColors.header,
        child: Column(
          children: [
            EcoAppBar(
              title: 'Impor Produk',
              leading: EcoIconButton(
                icon: Icons.arrow_back_rounded,
                tooltip: 'Kembali',
                onTap: () => Navigator.of(context).maybePop(),
              ),
            ),
            EcoTabBar(
              selected: _tab,
              onChanged: (index) => setState(() => _tab = index),
              padding: const EdgeInsets.fromLTRB(14, 0, 12, 0),
              items: const [
                EcoTabItem(label: 'DATA', icon: Icons.description_rounded),
                EcoTabItem(label: 'PRODUK', icon: Icons.inventory_2_rounded),
              ],
            ),
          ],
        ),
      ),
      bottom: Padding(
        padding: const EdgeInsets.fromLTRB(14, 8, 14, 10),
        child: EcoPillButton(
          key: const ValueKey('import-submit-button'),
          label: _busy ? 'MEMPROSES...' : 'LANJUT',
          onTap:
              (_busy ||
                  _preview == null ||
                  !_preview!.hasValidProducts ||
                  _imported)
              ? null
              : _runImport,
        ),
      ),
      body: IndexedStack(
        index: _tab,
        children: [_buildDataTab(), _buildProdukTab(state)],
      ),
    );
  }

  Widget _buildDataTab() {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 13),
            decoration: BoxDecoration(
              color: EcoColors.blueLight,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Padding(
                      padding: EdgeInsets.only(top: 2),
                      child: Icon(
                        Icons.live_help_rounded,
                        size: 36,
                        color: Color(0xFF5C6B85),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        'Berkas Excel (XLSX) 4 sheet atau CSV 12 kolom kamu harus mengikuti format yang telah ditentukan.',
                        style: ecoText(
                          size: 13.8,
                          color: const Color(0xFF5C6C88),
                          height: 1.28,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                SizedBox(
                  height: 46,
                  child: EcoPillButton(
                    key: const ValueKey('import-template-button'),
                    label: 'UNDUH CONTOH',
                    height: 46,
                    backgroundColor: EcoColors.blue,
                    foregroundColor: EcoColors.blueDark,
                    fontSize: 17,
                    onTap: _busy ? null : _downloadTemplate,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Text(
            'Berkas',
            style: ecoText(
              size: 15,
              weight: FontWeight.w700,
              color: const Color(0xFF757575),
            ),
          ),
          const SizedBox(height: 8),
          Container(
            height: 46,
            padding: const EdgeInsets.only(left: 14, right: 5),
            decoration: BoxDecoration(
              color: Colors.white,
              border: Border.all(color: const Color(0xFF6E6E6E), width: 1.1),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    _fileName ?? 'Tidak ada',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: ecoText(
                      size: 14.5,
                      color: _fileName == null
                          ? const Color(0xFF757575)
                          : const Color(0xFF4F4F4F),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Material(
                  color: EcoColors.header,
                  borderRadius: BorderRadius.circular(17),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    key: const ValueKey('import-pick-button'),
                    onTap: _busy ? null : _pickFile,
                    child: Container(
                      height: 34,
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      alignment: Alignment.center,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.folder_rounded,
                            size: 21,
                            color: EcoColors.greenDeep,
                          ),
                          const SizedBox(width: 7),
                          Text(
                            'CARI',
                            style: ecoText(
                              size: 15,
                              weight: FontWeight.w700,
                              color: EcoColors.greenDeep,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          Container(
            color: EcoColors.beige,
            padding: const EdgeInsets.fromLTRB(16, 15, 16, 17),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(
                      Icons.help_rounded,
                      size: 27,
                      color: EcoColors.brown,
                    ),
                    const SizedBox(width: 10),
                    Text(
                      'TIPS',
                      style: ecoText(
                        size: 20,
                        weight: FontWeight.w700,
                        color: EcoColors.brown,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 13),
                _TipBlock(
                  title: 'Nama',
                  child: Text(
                    'Nama harus diisi dan memiliki panjang maksimal 40 karakter.',
                    style: ecoText(
                      size: 13.6,
                      color: EcoColors.brown,
                      height: 1.3,
                    ),
                  ),
                ),
                _TipBlock(
                  title: 'Gambar',
                  child: Text.rich(
                    TextSpan(
                      style: ecoText(
                        size: 13.6,
                        color: EcoColors.brown,
                        height: 1.3,
                      ),
                      children: const [
                        TextSpan(
                          text:
                              'Jika produk kamu memakai gambar, kamu perlu memasukkan gambar tersebut secara manual ke folder ',
                        ),
                        TextSpan(
                          text: 'Pictures/ECO POS',
                          style: TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ],
                    ),
                  ),
                ),
                _TipBlock(
                  title: 'Formula',
                  last: true,
                  child: Text(
                    'Jangan memakai formula pada berkas Excel karena dapat merusak data produk yang diimpor.',
                    style: ecoText(
                      size: 13.6,
                      color: EcoColors.brown,
                      height: 1.3,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildProdukTab(EcoState state) {
    if (_fileName == null) {
      return const EcoEmptyPlaceholder(
        icon: Icons.inventory_2_rounded,
        title: 'Belum Ada Berkas Dipilih',
        message:
            'Pilih berkas Excel pada tab DATA terlebih dahulu untuk melihat daftar produk yang akan diimpor.',
      );
    }
    if (_parseError != null) {
      return SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 24),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: const Color(0xFFFFEBEE),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Berkas Tidak Valid',
                style: ecoText(
                  size: 14.5,
                  weight: FontWeight.w700,
                  color: const Color(0xFFB71C1C),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                _parseError!,
                style: ecoText(
                  size: 13.2,
                  color: const Color(0xFFB71C1C),
                  height: 1.3,
                ),
              ),
            ],
          ),
        ),
      );
    }
    final preview = _preview;
    if (preview == null) {
      return const EcoEmptyPlaceholder(
        icon: Icons.inventory_2_rounded,
        title: 'Belum Ada Produk',
        message: 'Pilih berkas untuk melihat preview produk.',
      );
    }
    if (_imported) {
      return _buildPreviewList(preview, imported: true, state: state);
    }
    return _buildPreviewList(preview, imported: false, state: state);
  }

  Widget _buildPreviewList(
    ProductImportPreview preview, {
    required bool imported,
    required EcoState state,
  }) {
    final hasIssues = preview.issues.isNotEmpty;
    final headerCount = 1 + (hasIssues ? 1 : 0);
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 24),
      itemCount: headerCount + preview.products.length,
      itemBuilder: (context, index) {
        if (index == 0) {
          return _buildSummaryCard(preview, imported: imported, state: state);
        }
        if (hasIssues && index == 1) {
          return _buildIssuesCard(preview.issues);
        }
        final productIndex = index - headerCount;
        return _buildProductTile(preview.products[productIndex], productIndex);
      },
    );
  }

  Widget _buildSummaryCard(
    ProductImportPreview preview, {
    required bool imported,
    required EcoState state,
  }) {
    final outcome = _outcome;
    if (imported) {
      final details = <String>[
        '${outcome?.processedCount ?? preview.products.length} produk tersimpan',
        if (preview.variantCount > 0) '${preview.variantCount} varian',
        if (preview.wholesaleCount > 0)
          '${preview.wholesaleCount} harga grosir',
        if (preview.optionCount > 0) '${preview.optionCount} pilihan',
      ];
      return Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: EcoColors.greenPale,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Icon(
              Icons.check_circle_rounded,
              size: 24,
              color: EcoColors.greenDeep,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Impor selesai · ${preview.products.length} produk dari $_fileName',
                    style: ecoText(
                      size: 13.5,
                      weight: FontWeight.w700,
                      color: EcoColors.greenDeep,
                      height: 1.3,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    '${details.join(' · ')} · total katalog ${state.products.length} produk',
                    style: ecoText(
                      size: 12,
                      color: EcoColors.greenDeep,
                      height: 1.3,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    final stats = <String>[
      '${preview.products.length} produk valid',
      if (preview.variantCount > 0) '${preview.variantCount} varian',
      if (preview.wholesaleCount > 0) '${preview.wholesaleCount} grosir',
      if (preview.optionCount > 0) '${preview.optionCount} pilihan',
      '${preview.errorCount} error',
    ];
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: EcoColors.blueLight,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(
            Icons.description_rounded,
            size: 28,
            color: Color(0xFF5C6B85),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _fileName!,
                  style: ecoText(
                    size: 14.5,
                    weight: FontWeight.w700,
                    color: const Color(0xFF40506B),
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  stats.join(' · '),
                  style: ecoText(
                    size: 12.5,
                    weight: FontWeight.w600,
                    color: const Color(0xFF40506B),
                    height: 1.3,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  preview.hasErrors
                      ? 'Baris valid dapat diimpor; baris error akan dilewati.'
                      : 'Semua baris valid. Periksa daftar lalu tekan LANJUT untuk menyimpan.',
                  style: ecoText(
                    size: 12.5,
                    color: const Color(0xFF5C6C88),
                    height: 1.3,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildIssuesCard(List<ProductImportIssue> issues) {
    const maxVisible = 25;
    final visible = issues.take(maxVisible).toList(growable: false);
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFFFEBEE),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xFFF5C2C7)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.error_outline_rounded,
                size: 22,
                color: Color(0xFFB71C1C),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '${issues.length} Baris Bermasalah',
                  style: ecoText(
                    size: 14,
                    weight: FontWeight.w700,
                    color: const Color(0xFFB71C1C),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          for (final issue in visible) ...[
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Text(
                '${issue.locationLabel.isNotEmpty ? '${issue.locationLabel}: ' : ''}${issue.message}',
                style: ecoText(
                  size: 12.5,
                  color: const Color(0xFF8E1B1B),
                  height: 1.3,
                ),
              ),
            ),
          ],
          if (issues.length > maxVisible)
            Text(
              '…dan ${issues.length - maxVisible} error lainnya.',
              style: ecoText(
                size: 12,
                weight: FontWeight.w600,
                color: const Color(0xFF8E1B1B),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildProductTile(Product product, int index) {
    final subtitle = [
      product.sku.trim().isEmpty ? 'Tanpa SKU' : product.sku,
      product.category,
      if (product.variants.isNotEmpty) '${product.variants.length} varian',
    ].join(' · ');
    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(bottom: BorderSide(color: Color(0xFFEEEEEE))),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 11),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: EcoColors.cover,
              borderRadius: BorderRadius.circular(9),
            ),
            alignment: Alignment.center,
            child: Text(
              '${index + 1}',
              style: ecoText(size: 13.5, color: EcoColors.text),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  product.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: ecoText(
                    size: 14,
                    weight: FontWeight.w700,
                    color: const Color(0xFF666666),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: ecoText(size: 12, color: EcoColors.text),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(
            formatRupiah(product.price),
            style: ecoText(
              size: 13.5,
              weight: FontWeight.w700,
              color: const Color(0xFF666666),
            ),
          ),
        ],
      ),
    );
  }
}

class _TipBlock extends StatelessWidget {
  const _TipBlock({
    required this.title,
    required this.child,
    this.last = false,
  });

  final String title;
  final Widget child;
  final bool last;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: last ? 0 : 9),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: ecoText(
              size: 17,
              weight: FontWeight.w700,
              color: EcoColors.brown,
              height: 1.2,
            ),
          ),
          const SizedBox(height: 4),
          child,
        ],
      ),
    );
  }
}
