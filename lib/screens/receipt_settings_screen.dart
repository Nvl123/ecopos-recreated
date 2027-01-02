import 'package:flutter/material.dart';

import '../data/media/media_service.dart';
import '../state.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/eco_media_image.dart';

/// Struk settings screen with UMUM, ATAS, BAWAH, and LIHAT CONTOH tabs.
class ReceiptSettingsScreen extends StatefulWidget {
  const ReceiptSettingsScreen({super.key});

  @override
  State<ReceiptSettingsScreen> createState() => _ReceiptSettingsScreenState();
}

class _ReceiptSettingsScreenState extends State<ReceiptSettingsScreen> {
  int _tab = 0;
  bool _initialized = false;

  late String _textSize;
  late bool _compactMode;
  late bool _printCustomerName;
  late bool _printCustomerPhone;
  late bool _printCustomerAddress;

  late final TextEditingController _storeNameCtrl;
  late final TextEditingController _storeAddr1Ctrl;
  late final TextEditingController _storeAddr2Ctrl;
  late final TextEditingController _storePhoneCtrl;
  late final TextEditingController _footerNoteCtrl;

  late String _footerAlign;
  late String _invoiceStyle;
  late String _signature;
  late bool _showPrintDate;
  late bool _showTotalItems;
  String _storeLogoKey = '';
  bool _isSavingLogo = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_initialized) {
      _initialized = true;
      final state = EcoScope.read(context);
      _textSize = state.receiptTextSize;
      _compactMode = state.receiptCompactMode;
      _printCustomerName = state.receiptPrintCustomerName;
      _printCustomerPhone = state.receiptPrintCustomerPhone;
      _printCustomerAddress = state.receiptPrintCustomerAddress;

      _storeNameCtrl = TextEditingController(text: state.receiptStoreName);
      _storeAddr1Ctrl = TextEditingController(text: state.receiptStoreAddress1);
      _storeAddr2Ctrl = TextEditingController(text: state.receiptStoreAddress2);
      _storePhoneCtrl = TextEditingController(text: state.receiptStorePhone);
      _footerNoteCtrl = TextEditingController(text: state.receiptFooterNote);

      _footerAlign = state.receiptFooterAlign;
      _invoiceStyle = state.receiptInvoiceStyle;
      _signature = state.receiptSignature;
      _showPrintDate = state.receiptShowPrintDate;
      _showTotalItems = state.receiptShowTotalItems;
      _storeLogoKey = state.receiptStoreLogoKey;
    }
  }

  @override
  void dispose() {
    _storeNameCtrl.dispose();
    _storeAddr1Ctrl.dispose();
    _storeAddr2Ctrl.dispose();
    _storePhoneCtrl.dispose();
    _footerNoteCtrl.dispose();
    super.dispose();
  }

  Future<String?> _pickOption({
    required String title,
    required List<String> options,
    required String selected,
  }) {
    return showModalBottomSheet<String>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => EcoSheetShell(
        padding: const EdgeInsets.fromLTRB(18, 2, 18, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: ecoText(
                size: 17,
                weight: FontWeight.w700,
                color: const Color(0xFF4D4D4D),
              ),
            ),
            const SizedBox(height: 6),
            for (final option in options)
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: Icon(
                  option == selected
                      ? Icons.radio_button_checked_rounded
                      : Icons.radio_button_off_rounded,
                  color: option == selected
                      ? EcoColors.greenDeep
                      : EcoColors.textSoft,
                ),
                title: Text(
                  option,
                  style: ecoText(
                    size: 15,
                    weight:
                        option == selected ? FontWeight.w700 : FontWeight.w400,
                    color: EcoColors.textDark,
                  ),
                ),
                onTap: () => Navigator.of(ctx).pop(option),
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _pickStoreLogo() async {
    if (_isSavingLogo) return;
    final choice = await showMediaSourceSheet(
      context,
      title: 'Logo Toko',
      hasExistingImage: _storeLogoKey.isNotEmpty,
    );
    if (choice == null || !mounted) return;
    if (choice == MediaSourceChoice.remove) {
      setState(() => _storeLogoKey = '');
      return;
    }

    final state = EcoScope.read(context);
    setState(() => _isSavingLogo = true);
    try {
      final result = await state.media.pickAndSaveImage(
        source: choice == MediaSourceChoice.camera
            ? MediaImageSource.camera
            : MediaImageSource.gallery,
        purpose: MediaPurpose.logo,
      );
      if (result == null || !mounted) return;
      setState(() => _storeLogoKey = result.key);
      showEcoSnack(
        context,
        result.uploadedToCloud
            ? 'Logo toko diunggah (${result.width} x ${result.height} px)'
            : 'Logo disimpan lokal (${result.width} x ${result.height} px)',
      );
    } on MediaException catch (error) {
      if (mounted) showEcoSnack(context, error.message);
    } catch (_) {
      if (mounted) showEcoSnack(context, 'Gagal memilih logo toko');
    } finally {
      if (mounted) setState(() => _isSavingLogo = false);
    }
  }

  void _save() {
    final state = EcoScope.read(context);
    state.setSetting(() {
      state.receiptTextSize = _textSize;
      state.receiptCompactMode = _compactMode;
      state.receiptPrintCustomerName = _printCustomerName;
      state.receiptPrintCustomerPhone = _printCustomerPhone;
      state.receiptPrintCustomerAddress = _printCustomerAddress;
      state.receiptStoreName = _storeNameCtrl.text.trim();
      state.receiptStoreLogoKey = _storeLogoKey;
      state.receiptStoreAddress1 = _storeAddr1Ctrl.text.trim();
      state.receiptStoreAddress2 = _storeAddr2Ctrl.text.trim();
      state.receiptStorePhone = _storePhoneCtrl.text.trim();
      state.receiptFooterNote = _footerNoteCtrl.text.trim();
      state.receiptFooterAlign = _footerAlign;
      state.receiptInvoiceStyle = _invoiceStyle;
      state.receiptSignature = _signature;
      state.receiptShowPrintDate = _showPrintDate;
      state.receiptShowTotalItems = _showTotalItems;
    });
    Navigator.of(context).pop();
    showEcoSnack(context, 'Pengaturan struk disimpan');
  }

  @override
  Widget build(BuildContext context) {
    return EcoScaffold(
      headerColor: EcoColors.header,
      bodyColor: _tab == 3 ? EcoColors.bg : Colors.white,
      bottomColor: Colors.white,
      header: Column(
        children: [
          EcoAppBar(
            title: 'Struk',
            leading: EcoIconButton(
              icon: Icons.arrow_back_rounded,
              tooltip: 'Kembali',
              onTap: () => Navigator.of(context).maybePop(),
            ),
            actions: [
              EcoIconButton(
                icon: Icons.preview_rounded,
                tooltip: 'Lihat contoh',
                onTap: () => setState(() => _tab = 3),
              ),
            ],
          ),
          EcoTabBar(
            selected: _tab,
            onChanged: (index) => setState(() => _tab = index),
            padding: const EdgeInsets.fromLTRB(14, 0, 12, 0),
            items: const [
              EcoTabItem(label: 'UMUM', icon: Icons.settings_rounded),
              EcoTabItem(label: 'ATAS', icon: Icons.vertical_align_top_rounded),
              EcoTabItem(
                label: 'BAWAH',
                icon: Icons.vertical_align_bottom_rounded,
              ),
              EcoTabItem(label: 'LIHAT CONTOH', icon: Icons.preview_rounded),
            ],
          ),
        ],
      ),
      bottom: Padding(
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
        child: EcoPillButton(
          label: _tab < 3 ? 'LANJUT' : 'SIMPAN',
          onTap: _tab < 3 ? () => setState(() => _tab += 1) : _save,
        ),
      ),
      body: IndexedStack(
        index: _tab,
        children: [
          _buildUmumTab(),
          _buildAtasTab(),
          _buildBawahTab(),
          _buildPreviewTab(),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Tab 0: UMUM
  // ---------------------------------------------------------------------------
  Widget _buildUmumTab() {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const _FormLabel('Ukuran Teks'),
          const SizedBox(height: 8),
          _DropdownPill(
            value: _textSize,
            onTap: () async {
              final picked = await _pickOption(
                title: 'Ukuran Teks',
                options: const ['Kecil', 'Normal', 'Besar'],
                selected: _textSize,
              );
              if (picked != null && mounted) {
                setState(() => _textSize = picked);
              }
            },
          ),
          const SizedBox(height: 16),
          _SubtitleSwitchRow(
            title: 'Mode Ringkas',
            subtitle: 'Lebih sedikit informasi yang akan tampil',
            value: _compactMode,
            onChanged: (v) => setState(() => _compactMode = v),
          ),
          const SizedBox(height: 20),
          Row(
            children: [
              const Icon(
                Icons.people_rounded,
                size: 25,
                color: Color(0xFF555555),
              ),
              const SizedBox(width: 12),
              Text(
                'PELANGGAN',
                style: ecoText(
                  size: 19,
                  weight: FontWeight.w700,
                  color: const Color(0xFF555555),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          EcoLabeledSwitchRow(
            label: 'Cetak nama pelanggan',
            value: _printCustomerName,
            onChanged: (v) => setState(() => _printCustomerName = v),
          ),
          const SizedBox(height: 6),
          EcoLabeledSwitchRow(
            label: 'Cetak nomor hp pelanggan',
            value: _printCustomerPhone,
            onChanged: (v) => setState(() => _printCustomerPhone = v),
          ),
          const SizedBox(height: 6),
          EcoLabeledSwitchRow(
            label: 'Cetak alamat pelanggan',
            value: _printCustomerAddress,
            onChanged: (v) => setState(() => _printCustomerAddress = v),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Tab 1: ATAS
  // ---------------------------------------------------------------------------
  Widget _buildAtasTab() {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.all(15),
            decoration: BoxDecoration(
              color: EcoColors.greenPale,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                const Icon(
                  Icons.live_help_rounded,
                  size: 38,
                  color: Color(0xFF2E5E2A),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Text(
                    'Informasi toko kamu akan tercetak pada struk.',
                    style: ecoText(
                      size: 14,
                      color: const Color(0xFF2E5E2A),
                      height: 1.35,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          const _FormLabel('Logo Toko'),
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Material(
                color: EcoColors.header,
                borderRadius: BorderRadius.circular(8),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  key: const ValueKey('pick-store-logo'),
                  onTap: _pickStoreLogo,
                  child: SizedBox(
                    width: 200,
                    height: 110,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        EcoMediaImage(
                          imageKey: _storeLogoKey,
                          width: 200,
                          height: 110,
                          fit: BoxFit.contain,
                          fallbackBuilder: (_) => const Center(
                            child: Icon(
                              Icons.add_photo_alternate_rounded,
                              size: 34,
                              color: EcoColors.greenDeep,
                            ),
                          ),
                        ),
                        if (_storeLogoKey.isNotEmpty && !_isSavingLogo)
                          Positioned(
                            right: 6,
                            bottom: 6,
                            child: Container(
                              width: 28,
                              height: 28,
                              decoration: BoxDecoration(
                                color: Colors.black54,
                                borderRadius: BorderRadius.circular(14),
                              ),
                              child: const Icon(
                                Icons.edit_rounded,
                                size: 16,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        if (_isSavingLogo)
                          const ColoredBox(
                            color: Colors.black38,
                            child: Center(
                              child: SizedBox(
                                width: 24,
                                height: 24,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2.5,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Text(
                    'Ukuran maksimum untuk logo adalah 300 x 150 pixel.',
                    style: ecoText(
                      size: 13,
                      color: const Color(0xFF666666),
                      height: 1.3,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          const _FormLabel('Nama Toko'),
          const SizedBox(height: 8),
          EcoOutlinedField(
            child: TextField(
              controller: _storeNameCtrl,
              style: ecoText(size: 15.5, color: const Color(0xFF555555)),
              cursorColor: EcoColors.greenDeep,
              textInputAction: TextInputAction.next,
              decoration: const InputDecoration(
                isCollapsed: true,
                border: InputBorder.none,
              ),
            ),
          ),
          const SizedBox(height: 16),
          const _FormLabel('Alamat Toko'),
          const SizedBox(height: 8),
          EcoOutlinedField(
            child: TextField(
              controller: _storeAddr1Ctrl,
              style: ecoText(size: 15.5, color: const Color(0xFF555555)),
              cursorColor: EcoColors.greenDeep,
              textInputAction: TextInputAction.next,
              decoration: const InputDecoration(
                isCollapsed: true,
                border: InputBorder.none,
              ),
            ),
          ),
          const SizedBox(height: 8),
          EcoOutlinedField(
            child: TextField(
              controller: _storeAddr2Ctrl,
              style: ecoText(size: 15.5, color: const Color(0xFF555555)),
              cursorColor: EcoColors.greenDeep,
              textInputAction: TextInputAction.next,
              decoration: const InputDecoration(
                isCollapsed: true,
                border: InputBorder.none,
              ),
            ),
          ),
          const SizedBox(height: 16),
          const _FormLabel('Nomor Telepon Toko'),
          const SizedBox(height: 8),
          EcoOutlinedField(
            child: TextField(
              controller: _storePhoneCtrl,
              keyboardType: TextInputType.phone,
              style: ecoText(size: 15.5, color: const Color(0xFF555555)),
              cursorColor: EcoColors.greenDeep,
              decoration: const InputDecoration(
                isCollapsed: true,
                border: InputBorder.none,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Tab 2: BAWAH
  // ---------------------------------------------------------------------------
  Widget _buildBawahTab() {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const _FormLabel('Catatan Kaki'),
          const SizedBox(height: 8),
          Container(
            height: 112,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: const Color(0xFFC6C6C6), width: 1.1),
            ),
            child: TextField(
              controller: _footerNoteCtrl,
              maxLines: null,
              expands: true,
              textAlignVertical: TextAlignVertical.top,
              style: ecoText(size: 15, color: const Color(0xFF555555)),
              cursorColor: EcoColors.greenDeep,
              decoration: const InputDecoration(
                isCollapsed: true,
                border: InputBorder.none,
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(left: 14, top: 8),
            child: Text(
              'Tercetak pada bagian bawah struk',
              style: ecoText(size: 13, color: const Color(0xFF666666)),
            ),
          ),
          const SizedBox(height: 16),
          const _FormLabel('Posisi Teks'),
          const SizedBox(height: 8),
          _DropdownPill(
            value: _footerAlign,
            onTap: () async {
              final picked = await _pickOption(
                title: 'Posisi Teks',
                options: const ['Kiri', 'Tengah', 'Kanan'],
                selected: _footerAlign,
              );
              if (picked != null && mounted) {
                setState(() => _footerAlign = picked);
              }
            },
          ),
          const SizedBox(height: 16),
          const _FormLabel('Nomor Invoice'),
          const SizedBox(height: 8),
          _DropdownPill(
            value: _invoiceStyle,
            onTap: () async {
              final picked = await _pickOption(
                title: 'Nomor Invoice',
                options: const ['Teks', 'Barcode', 'QR Code', 'Sembunyikan'],
                selected: _invoiceStyle,
              );
              if (picked != null && mounted) {
                setState(() => _invoiceStyle = picked);
              }
            },
          ),
          const SizedBox(height: 16),
          const _FormLabel('Tanda Tangan'),
          const SizedBox(height: 8),
          _DropdownPill(
            value: _signature,
            onTap: () async {
              final picked = await _pickOption(
                title: 'Tanda Tangan',
                options: const ['Kosong', '1 Kolom', '2 Kolom'],
                selected: _signature,
              );
              if (picked != null && mounted) {
                setState(() => _signature = picked);
              }
            },
          ),
          const SizedBox(height: 16),
          EcoLabeledSwitchRow(
            label: 'Munculkan tanggal cetak',
            value: _showPrintDate,
            onChanged: (v) => setState(() => _showPrintDate = v),
          ),
          const SizedBox(height: 10),
          _SubtitleSwitchRow(
            title: 'Munculkan total barang',
            subtitle: 'Tidak muncul jika jumlah barang kosong',
            value: _showTotalItems,
            onChanged: (v) => setState(() => _showTotalItems = v),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Tab 3: LIHAT CONTOH
  // ---------------------------------------------------------------------------
  Widget _buildPreviewTab() {
    final storeName = _storeNameCtrl.text.trim();
    final addr1 = _storeAddr1Ctrl.text.trim();
    final addr2 = _storeAddr2Ctrl.text.trim();
    final phone = _storePhoneCtrl.text.trim();
    final footerNote = _footerNoteCtrl.text.trim();

    final TextAlign footerAlign = switch (_footerAlign) {
      'Kiri' => TextAlign.left,
      'Kanan' => TextAlign.right,
      _ => TextAlign.center,
    };

    const ink = Color(0xFF1F1F1F);

    return SingleChildScrollView(
      padding: const EdgeInsets.all(14),
      child: Container(
        width: double.infinity,
        color: Colors.white,
        padding: const EdgeInsets.fromLTRB(16, 18, 16, 22),
        child: DefaultTextStyle(
          style: ecoText(size: 13.5, color: ink, height: 1.35),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_storeLogoKey.isNotEmpty) ...[
                Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(
                      maxWidth: 180,
                      maxHeight: 75,
                    ),
                    child: EcoMediaImage(
                      imageKey: _storeLogoKey,
                      fit: BoxFit.contain,
                      fallbackBuilder: (_) => const SizedBox.shrink(),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
              ],
              if (storeName.isNotEmpty) ...[
                Text(
                  storeName.toUpperCase(),
                  textAlign: TextAlign.center,
                  style: ecoText(size: 15.5, weight: FontWeight.w700, color: ink),
                ),
                if (addr1.isNotEmpty)
                  Text(addr1, textAlign: TextAlign.center),
                if (addr2.isNotEmpty)
                  Text(addr2, textAlign: TextAlign.center),
                if (phone.isNotEmpty)
                  Text(phone, textAlign: TextAlign.center),
                const SizedBox(height: 8),
              ],
              const DashedDivider(color: Color(0xFF3A3A3A), dashWidth: 5, dashGap: 3),
              const SizedBox(height: 10),
              const Text('Tanggal: 14 Feb 2009 06.31'),
              const Text('Catatan: Tanpa cabe'),
              const SizedBox(height: 10),
              const DashedDivider(color: Color(0xFF3A3A3A), dashWidth: 5, dashGap: 3),
              const SizedBox(height: 10),
              const Text(
                'KENTANG GORENG',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              const _PreviewItemRow(
                qty: '2pcs',
                unitPrice: '100,00',
                total: '200,00',
              ),
              const Padding(
                padding: EdgeInsets.only(left: 12),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        'UKURAN: JUMBO',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                    Text(
                      '6,00',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ],
                ),
              ),
              const Padding(
                padding: EdgeInsets.only(left: 12),
                child: Text(
                  'EKSTRA: SAUS TOMAT',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
              const Text(
                'HAMBURGER',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              const _PreviewItemRow(
                qty: '1pcs',
                unitPrice: '2.000,00',
                total: '2.000,00',
              ),
              const Text(
                'PUDDING COKELAT',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              const _PreviewItemRow(
                qty: '80pcs',
                unitPrice: '15,00',
                total: '1.200,00',
              ),
              const SizedBox(height: 12),
              const DashedDivider(color: Color(0xFF3A3A3A), dashWidth: 5, dashGap: 3),
              const SizedBox(height: 10),
              const _PreviewSummaryRow(label: 'Subtotal', value: '3.400,00'),
              const _PreviewSummaryRow(label: 'Pengiriman', value: '5,00'),
              const _PreviewSummaryRow(label: 'Layanan (5%)', value: '170,00'),
              const _PreviewSummaryRow(label: 'Pajak (10%)', value: '357,50'),
              const SizedBox(height: 14),
              const _PreviewSummaryRow(
                label: 'Total Akhir',
                value: 'Rp3.932,50',
                bold: true,
              ),
              const _PreviewSummaryRow(
                label: 'Pembayaran',
                value: 'Rp3.932,50',
                bold: true,
              ),
              const _PreviewSummaryRow(
                label: 'Kembali',
                value: 'Rp0,00',
                bold: true,
              ),
              const SizedBox(height: 4),
              Text(
                'LUNAS',
                textAlign: TextAlign.right,
                style: ecoText(size: 21, weight: FontWeight.w900, color: ink),
              ),
              const SizedBox(height: 12),
              if (_showTotalItems) ...[
                Text(
                  'Total Barang: 83',
                  textAlign: TextAlign.center,
                  style: ecoText(size: 13, color: ink),
                ),
                const SizedBox(height: 2),
              ],
              Text(
                'Antrian: 42',
                textAlign: TextAlign.center,
                style: ecoText(size: 13.5, color: ink),
              ),
              if (_invoiceStyle != 'Sembunyikan') ...[
                const SizedBox(height: 2),
                Text(
                  'IN/200902142/GE8-B3D',
                  textAlign: TextAlign.center,
                  style: ecoText(size: 13, color: ink),
                ),
              ],
              if (_showPrintDate) ...[
                const SizedBox(height: 2),
                Text(
                  '28 Des 2026 17.06',
                  textAlign: TextAlign.center,
                  style: ecoText(size: 13, color: ink),
                ),
              ],
              if (footerNote.isNotEmpty) ...[
                const SizedBox(height: 10),
                Text(
                  footerNote,
                  textAlign: footerAlign,
                  style: ecoText(size: 13, color: ink),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _FormLabel extends StatelessWidget {
  const _FormLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: ecoText(
        size: 15,
        weight: FontWeight.w700,
        color: const Color(0xFF555555),
      ),
    );
  }
}

class _DropdownPill extends StatelessWidget {
  const _DropdownPill({required this.value, required this.onTap});

  final String value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return EcoOutlinedField(
      onTap: onTap,
      child: Row(
        children: [
          Expanded(
            child: Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: ecoText(size: 16, color: const Color(0xFF666666)),
            ),
          ),
          const Icon(
            Icons.keyboard_arrow_down_rounded,
            size: 25,
            color: Color(0xFF666666),
          ),
        ],
      ),
    );
  }
}

class _SubtitleSwitchRow extends StatelessWidget {
  const _SubtitleSwitchRow({
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
  });

  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: () => onChanged(!value),
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: ecoText(
                      size: 15,
                      weight: FontWeight.w700,
                      color: const Color(0xFF555555),
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: ecoText(
                      size: 12.5,
                      color: const Color(0xFF757575),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            EcoSwitch(value: value, onChanged: onChanged),
          ],
        ),
      ),
    );
  }
}

class _PreviewItemRow extends StatelessWidget {
  const _PreviewItemRow({
    required this.qty,
    required this.unitPrice,
    required this.total,
  });

  final String qty;
  final String unitPrice;
  final String total;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        SizedBox(width: 72, child: Text(qty)),
        Expanded(child: Text(unitPrice)),
        Text(total, style: const TextStyle(fontWeight: FontWeight.w700)),
      ],
    );
  }
}

class _PreviewSummaryRow extends StatelessWidget {
  const _PreviewSummaryRow({
    required this.label,
    required this.value,
    this.bold = false,
  });

  final String label;
  final String value;
  final bool bold;

  @override
  Widget build(BuildContext context) {
    final weight = bold ? FontWeight.w700 : FontWeight.w400;
    return Row(
      children: [
        Expanded(
          child: Text(label, style: TextStyle(fontWeight: weight)),
        ),
        Text(value, style: const TextStyle(fontWeight: FontWeight.w700)),
      ],
    );
  }
}
