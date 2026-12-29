import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models.dart';
import '../state.dart';
import '../theme.dart';
import '../utils/format.dart';
import '../widgets/common.dart';

/// Tambah Diskon / Ubah Diskon screen with INFO and PRODUK tabs.
class AddDiscountScreen extends StatefulWidget {
  const AddDiscountScreen({super.key, this.discount});

  final DiscountItem? discount;

  @override
  State<AddDiscountScreen> createState() => _AddDiscountScreenState();
}

class _AddDiscountScreenState extends State<AddDiscountScreen> {
  int _tab = 0;

  late final TextEditingController _nameCtrl;
  late final TextEditingController _promoCtrl;
  late final TextEditingController _descCtrl;
  late final TextEditingController _valueCtrl;

  late bool _isPercent;
  late bool _restrictToProducts;
  late Set<String> _selectedProductIds;

  bool get _isEdit => widget.discount != null;
  bool get _canSubmit => _nameCtrl.text.trim().isNotEmpty;

  @override
  void initState() {
    super.initState();
    final d = widget.discount;
    _nameCtrl = TextEditingController(text: d?.name ?? '');
    _promoCtrl = TextEditingController(text: d?.promoCode ?? '');
    _descCtrl = TextEditingController(text: d?.description ?? '');
    _isPercent = d?.isPercent ?? false;
    _valueCtrl = TextEditingController(
      text: d != null ? d.value.toString() : '0',
    );
    _restrictToProducts = d?.restrictToProducts ?? false;
    _selectedProductIds = Set<String>.from(d?.productIds ?? const []);
    _nameCtrl.addListener(() {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _promoCtrl.dispose();
    _descCtrl.dispose();
    _valueCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickValueType() async {
    final picked = await showModalBottomSheet<bool>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => EcoSheetShell(
        padding: const EdgeInsets.fromLTRB(18, 2, 18, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Jenis Nilai Diskon',
              style: ecoText(
                size: 17,
                weight: FontWeight.w700,
                color: const Color(0xFF4D4D4D),
              ),
            ),
            const SizedBox(height: 6),
            for (final (label, percent) in const [
              ('Tetap', false),
              ('Persen', true),
            ])
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: Icon(
                  _isPercent == percent
                      ? Icons.radio_button_checked_rounded
                      : Icons.radio_button_off_rounded,
                  color: _isPercent == percent
                      ? EcoColors.greenDeep
                      : EcoColors.textSoft,
                ),
                title: Text(
                  label,
                  style: ecoText(
                    size: 15,
                    weight: _isPercent == percent
                        ? FontWeight.w700
                        : FontWeight.w400,
                    color: EcoColors.textDark,
                  ),
                ),
                onTap: () => Navigator.of(ctx).pop(percent),
              ),
          ],
        ),
      ),
    );
    if (picked != null && mounted) {
      setState(() => _isPercent = picked);
    }
  }

  Future<void> _confirmDelete() async {
    final d = widget.discount;
    if (d == null) return;
    final ok = await showEcoConfirmDialog(
      context,
      title: 'Hapus Diskon',
      message: 'Hapus diskon "${d.name}"?',
      confirmLabel: 'Hapus',
      confirmColor: const Color(0xFFD9534F),
    );
    if (ok != true || !mounted) return;
    EcoScope.read(context).removeDiscount(d.id);
    Navigator.of(context).pop();
    showEcoSnack(context, 'Diskon "${d.name}" dihapus');
  }

  void _save() {
    if (!_canSubmit) return;
    final state = EcoScope.read(context);
    final name = _nameCtrl.text.trim();
    final saved = DiscountItem(
      id: widget.discount?.id ?? 'disc-${DateTime.now().microsecondsSinceEpoch}',
      name: name,
      promoCode: _promoCtrl.text.trim(),
      description: _descCtrl.text.trim(),
      isPercent: _isPercent,
      value: parseFormattedInt(_valueCtrl.text),
      restrictToProducts: _restrictToProducts,
      productIds: _selectedProductIds.toList(),
    );
    if (_isEdit) {
      state.updateDiscount(saved);
      Navigator.of(context).pop();
      showEcoSnack(context, 'Diskon "$name" diperbarui');
    } else {
      state.addDiscount(saved);
      Navigator.of(context).pop();
      showEcoSnack(context, 'Diskon "$name" ditambahkan');
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = EcoScope.of(context);
    return EcoScaffold(
      headerColor: EcoColors.header,
      bodyColor: Colors.white,
      bottomColor: Colors.white,
      header: Column(
        children: [
          EcoAppBar(
            title: _isEdit ? 'Ubah Diskon' : 'Tambah Diskon',
            leading: EcoIconButton(
              icon: Icons.close_rounded,
              tooltip: 'Tutup',
              onTap: () => Navigator.of(context).maybePop(),
            ),
            actions: [
              if (_isEdit)
                EcoIconButton(
                  icon: Icons.delete_forever_rounded,
                  tooltip: 'Hapus diskon',
                  onTap: _confirmDelete,
                ),
            ],
          ),
          EcoTabBar(
            selected: _tab,
            onChanged: (index) => setState(() => _tab = index),
            padding: const EdgeInsets.fromLTRB(14, 0, 12, 0),
            items: const [
              EcoTabItem(label: 'INFO', icon: Icons.info_rounded),
              EcoTabItem(label: 'PRODUK', icon: Icons.inventory_2_rounded),
            ],
          ),
        ],
      ),
      bottom: Padding(
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
        child: EcoPillButton(
          label: _tab == 0 ? 'LANJUT' : 'SIMPAN',
          onTap: _canSubmit
              ? (_tab == 0 ? () => setState(() => _tab = 1) : _save)
              : null,
        ),
      ),
      body: IndexedStack(
        index: _tab,
        children: [
          _buildInfoTab(),
          _buildProdukTab(state),
        ],
      ),
    );
  }

  Widget _buildInfoTab() {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const _DiscountLabel('Nama'),
          const SizedBox(height: 8),
          EcoOutlinedField(
            child: TextField(
              controller: _nameCtrl,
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
          const _DiscountLabel('Kode Promo (Opsional)'),
          const SizedBox(height: 8),
          EcoOutlinedField(
            child: TextField(
              controller: _promoCtrl,
              style: ecoText(size: 15.5, color: const Color(0xFF555555)),
              cursorColor: EcoColors.greenDeep,
              textCapitalization: TextCapitalization.characters,
              textInputAction: TextInputAction.next,
              decoration: const InputDecoration(
                isCollapsed: true,
                border: InputBorder.none,
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(left: 14, top: 8),
            child: Text(
              'Akan dicetak pada struk',
              style: ecoText(size: 13, color: const Color(0xFF666666)),
            ),
          ),
          const SizedBox(height: 16),
          const _DiscountLabel('Deskripsi (Opsional)'),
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
              controller: _descCtrl,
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
          const SizedBox(height: 16),
          const _DiscountLabel('Nilai'),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                flex: 48,
                child: EcoOutlinedField(
                  onTap: _pickValueType,
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          _isPercent ? 'Persen' : 'Tetap',
                          style: ecoText(
                            size: 15.5,
                            color: const Color(0xFF666666),
                          ),
                        ),
                      ),
                      const Icon(
                        Icons.keyboard_arrow_down_rounded,
                        size: 24,
                        color: Color(0xFF666666),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 52,
                child: EcoOutlinedField(
                  child: Row(
                    children: [
                      if (!_isPercent) ...[
                        Text(
                          'Rp',
                          style: ecoText(
                            size: 15.5,
                            weight: FontWeight.w700,
                            color: const Color(0xFF666666),
                          ),
                        ),
                        const SizedBox(width: 12),
                      ],
                      Expanded(
                        child: TextField(
                          controller: _valueCtrl,
                          keyboardType: TextInputType.number,
                          inputFormatters: [
                            FilteringTextInputFormatter.allow(
                              RegExp(r'[0-9.]'),
                            ),
                          ],
                          style: ecoText(
                            size: 15.5,
                            color: const Color(0xFF8A8A8A),
                          ),
                          cursorColor: EcoColors.greenDeep,
                          decoration: const InputDecoration(
                            isCollapsed: true,
                            border: InputBorder.none,
                          ),
                        ),
                      ),
                      if (_isPercent) ...[
                        const SizedBox(width: 8),
                        Text(
                          '%',
                          style: ecoText(
                            size: 15.5,
                            weight: FontWeight.w700,
                            color: const Color(0xFF666666),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildProdukTab(EcoState state) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
      children: [
        InkWell(
          onTap: () => setState(() => _restrictToProducts = !_restrictToProducts),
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
                        'Dengan Produk',
                        style: ecoText(
                          size: 15.5,
                          weight: FontWeight.w700,
                          color: const Color(0xFF555555),
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Terapkan untuk produk tertentu saja.',
                        style: ecoText(
                          size: 13.5,
                          color: const Color(0xFF666666),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                EcoSwitch(
                  value: _restrictToProducts,
                  onChanged: (v) => setState(() => _restrictToProducts = v),
                ),
              ],
            ),
          ),
        ),
        if (_restrictToProducts) ...[
          const SizedBox(height: 12),
          const Divider(height: 1, color: Color(0xFFEAEAEA)),
          for (final product in state.products)
            InkWell(
              onTap: () {
                setState(() {
                  if (_selectedProductIds.contains(product.id)) {
                    _selectedProductIds.remove(product.id);
                  } else {
                    _selectedProductIds.add(product.id);
                  }
                });
              },
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 11),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            product.name,
                            style: ecoText(
                              size: 14.5,
                              weight: FontWeight.w600,
                              color: const Color(0xFF555555),
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            formatRupiah(product.price),
                            style: ecoText(
                              size: 12.5,
                              color: EcoColors.textSoft,
                            ),
                          ),
                        ],
                      ),
                    ),
                    EcoRoundCheckbox(
                      value: _selectedProductIds.contains(product.id),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ],
    );
  }
}

class _DiscountLabel extends StatelessWidget {
  const _DiscountLabel(this.text);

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
