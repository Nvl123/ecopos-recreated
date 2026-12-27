import 'package:flutter/material.dart';

import '../state.dart';
import '../theme.dart';
import '../utils/format.dart';
import '../widgets/common.dart';

/// Impor Produk screen with DATA and PRODUK tabs.
class ImportScreen extends StatefulWidget {
  const ImportScreen({super.key});

  @override
  State<ImportScreen> createState() => _ImportScreenState();
}

class _ImportScreenState extends State<ImportScreen> {
  int _tab = 0;
  String? _fileName;
  bool _imported = false;

  Future<void> _pickFile() async {
    const files = [
      'contoh_produk.xlsx',
      'daftar_produk_toko.xlsx',
      'stok_gudang.xlsx',
    ];
    final picked = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => EcoSheetShell(
        padding: const EdgeInsets.fromLTRB(18, 2, 18, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Pilih Berkas Excel',
              style: ecoText(
                size: 17,
                weight: FontWeight.w700,
                color: const Color(0xFF4D4D4D),
              ),
            ),
            const SizedBox(height: 2),
            Text(
              'Simulasi berkas dari perangkat',
              style: ecoText(size: 12.5, color: EcoColors.textSoft),
            ),
            const SizedBox(height: 8),
            for (final file in files)
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: const Icon(
                  Icons.description_rounded,
                  size: 26,
                  color: Color(0xFF3C8B4B),
                ),
                title: Text(
                  file,
                  style: ecoText(
                    size: 14.5,
                    weight: FontWeight.w500,
                    color: EcoColors.textDark,
                  ),
                ),
                subtitle: Text(
                  'Berkas Excel \u00B7 XLSX',
                  style: ecoText(size: 11.5, color: EcoColors.textSoft),
                ),
                trailing: const Icon(
                  Icons.chevron_right_rounded,
                  size: 22,
                  color: EcoColors.textFaint,
                ),
                onTap: () => Navigator.of(ctx).pop(file),
              ),
          ],
        ),
      ),
    );
    if (picked != null && mounted) {
      setState(() {
        _fileName = picked;
        _imported = false;
      });
      showEcoSnack(context, '$picked dipilih');
    }
  }

  Future<void> _runImport() async {
    if (_fileName == null) return;
    final ok = await showEcoConfirmDialog(
      context,
      title: 'Impor Produk',
      message:
          'Impor produk dari $_fileName? Produk dengan SKU yang sama akan diperbarui.',
      confirmLabel: 'Impor',
    );
    if (ok != true || !mounted) return;
    setState(() {
      _imported = true;
      _tab = 1;
    });
    showEcoSnack(context, 'Produk dari $_fileName berhasil diimpor (demo)');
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
                EcoTabItem(
                  label: 'PRODUK',
                  icon: Icons.inventory_2_rounded,
                ),
              ],
            ),
          ],
        ),
      ),
      bottom: Padding(
        padding: const EdgeInsets.fromLTRB(14, 8, 14, 10),
        child: EcoPillButton(
          label: 'LANJUT',
          onTap: (_fileName == null || _imported) ? null : _runImport,
        ),
      ),
      body: IndexedStack(
        index: _tab,
        children: [
          _buildDataTab(),
          _buildProdukTab(state),
        ],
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
                        'Berkas Excel (XLSX) kamu harus mengikuti format yang telah ditentukan.',
                        style: ecoText(
                          size: 13.8,
                          color: Color(0xFF5C6C88),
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
                    label: 'UNDUH CONTOH',
                    height: 46,
                    backgroundColor: EcoColors.blue,
                    foregroundColor: EcoColors.blueDark,
                    fontSize: 17,
                    onTap: () => showEcoInfoDialog(
                      context,
                      title: 'Unduh Contoh',
                      message:
                          'Contoh format berkas Excel produk berhasil disiapkan (demo UI).',
                    ),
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
                    onTap: _pickFile,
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
    if (!_imported) {
      return SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: EcoColors.blueLight,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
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
                        const SizedBox(height: 2),
                        Text(
                          'Berkas siap diperiksa. Tekan LANJUT untuk memulai impor.',
                          style: ecoText(
                            size: 12.5,
                            color: Color(0xFF5C6C88),
                            height: 1.3,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 24),
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: EcoColors.greenPale,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Row(
            children: [
              const Icon(
                Icons.check_circle_rounded,
                size: 24,
                color: EcoColors.greenDeep,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Impor selesai \u00B7 ${state.products.length} produk dari $_fileName',
                  style: ecoText(
                    size: 13.5,
                    weight: FontWeight.w700,
                    color: EcoColors.greenDeep,
                    height: 1.3,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: const Color(0xFFECECEC)),
          ),
          child: Column(
            children: [
              for (var i = 0; i < state.products.length; i++) ...[
                Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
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
                          '${i + 1}',
                          style: ecoText(size: 13.5, color: EcoColors.text),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              state.products[i].name,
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
                              '${state.products[i].sku} \u00B7 ${state.products[i].category}',
                              style: ecoText(size: 12, color: EcoColors.text),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        formatRupiah(state.products[i].price),
                        style: ecoText(
                          size: 13.5,
                          weight: FontWeight.w700,
                          color: const Color(0xFF666666),
                        ),
                      ),
                    ],
                  ),
                ),
                if (i != state.products.length - 1)
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 14),
                    child: Divider(height: 1, color: Color(0xFFEEEEEE)),
                  ),
              ],
            ],
          ),
        ),
      ],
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
