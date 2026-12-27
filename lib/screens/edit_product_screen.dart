import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models.dart';
import '../state.dart';
import '../theme.dart';
import '../utils/format.dart';
import '../widgets/common.dart';

/// Ubah Produk / Tambah Produk screen with INFO, HARGA, and PILIHAN tabs.
class EditProductScreen extends StatefulWidget {
  const EditProductScreen({super.key, this.product});

  final Product? product;

  @override
  State<EditProductScreen> createState() => _EditProductScreenState();
}

class _EditProductScreenState extends State<EditProductScreen> {
  int _tab = 0;

  late final TextEditingController _nameController;
  late final TextEditingController _skuController;
  late final TextEditingController _barcodeController;
  late final TextEditingController _priceController;
  late final TextEditingController _costController;
  late final TextEditingController _stockController;

  late String _category;
  late String _unit;
  late bool _isFeatured;
  late bool _hasVariants;
  late bool _wholesaleEnabled;
  late bool _trackStock;
  late List<ProductOption> _options;

  bool get _isEdit => widget.product != null;

  @override
  void initState() {
    super.initState();
    final p = widget.product;
    _nameController = TextEditingController(text: p?.name ?? '');
    _skuController = TextEditingController(text: p?.sku ?? '');
    _barcodeController = TextEditingController(text: p?.barcode ?? '');
    _priceController = TextEditingController(
      text: p != null ? formatNumber(p.price) : '0',
    );
    _costController = TextEditingController(
      text: formatNumber(p?.costPrice ?? 0),
    );
    _stockController = TextEditingController(
      text: (p?.stock ?? 0).toString(),
    );
    _category = p?.category ?? 'Tanpa Kategori';
    _unit = p?.unit ?? 'pcs';
    _isFeatured = p?.isFeatured ?? false;
    _hasVariants = p?.hasVariants ?? false;
    _wholesaleEnabled = p?.wholesaleEnabled ?? false;
    _trackStock = p?.trackStock ?? false;
    _options = List<ProductOption>.from(p?.options ?? const []);
    _nameController.addListener(() {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _nameController.dispose();
    _skuController.dispose();
    _barcodeController.dispose();
    _priceController.dispose();
    _costController.dispose();
    _stockController.dispose();
    super.dispose();
  }

  Future<void> _confirmDelete() async {
    final p = widget.product;
    if (p == null) return;
    final ok = await showEcoConfirmDialog(
      context,
      title: 'Hapus Produk',
      message: 'Produk "${p.name}" akan dihapus dari daftar produk.',
      confirmLabel: 'Hapus',
      confirmColor: const Color(0xFFD9534F),
    );
    if (ok != true || !mounted) return;
    EcoScope.read(context).deleteProduct(p.id);
    Navigator.of(context).pop();
    showEcoSnack(context, 'Produk "${p.name}" dihapus');
  }

  Future<void> _pickCategory() async {
    final state = EcoScope.read(context);
    final selected = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => EcoSheetShell(
        padding: const EdgeInsets.fromLTRB(18, 2, 18, 16),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(ctx).size.height * 0.62,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Pilih Kategori',
                style: ecoText(
                  size: 17,
                  weight: FontWeight.w700,
                  color: const Color(0xFF4D4D4D),
                ),
              ),
              const SizedBox(height: 8),
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    _CategoryPickTile(
                      name: 'Tanpa Kategori',
                      color: EcoColors.chipGray,
                      selected: _category == 'Tanpa Kategori',
                      onTap: () => Navigator.of(ctx).pop('Tanpa Kategori'),
                    ),
                    for (final item in state.categoryItems)
                      _CategoryPickTile(
                        name: item.name,
                        color: item.color,
                        selected: _category == item.name,
                        onTap: () => Navigator.of(ctx).pop(item.name),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (selected != null && mounted) {
      setState(() => _category = selected);
    }
  }

  Future<void> _pickUnit() async {
    final units = EcoScope.read(context).availableUnits;
    final selected = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => EcoSheetShell(
        padding: const EdgeInsets.fromLTRB(18, 2, 18, 16),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(ctx).size.height * 0.56,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Pilih Satuan',
                style: ecoText(
                  size: 17,
                  weight: FontWeight.w700,
                  color: const Color(0xFF4D4D4D),
                ),
              ),
              const SizedBox(height: 8),
              Flexible(
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: units.length,
                  itemBuilder: (context, index) {
                    final unit = units[index];
                    final active = _unit == unit;
                    return ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(
                        active
                            ? Icons.radio_button_checked_rounded
                            : Icons.radio_button_off_rounded,
                        color: active
                            ? EcoColors.greenDeep
                            : EcoColors.textSoft,
                      ),
                      title: Text(
                        unit,
                        style: ecoText(
                          size: 15,
                          weight: active ? FontWeight.w700 : FontWeight.w400,
                          color: EcoColors.textDark,
                        ),
                      ),
                      onTap: () => Navigator.of(ctx).pop(unit),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (selected != null && mounted) {
      setState(() => _unit = selected);
    }
  }

  Future<void> _addOption() async {
    final nameCtrl = TextEditingController();
    final priceCtrl = TextEditingController(text: '0');
    final option = await showDialog<ProductOption>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Pilihan Baru'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameCtrl,
              autofocus: true,
              style: ecoText(size: 14.5, color: EcoColors.textDark),
              cursorColor: EcoColors.greenDeep,
              decoration: InputDecoration(
                labelText: 'Nama pilihan',
                labelStyle: ecoText(size: 14, color: EcoColors.text),
                hintText: 'Contoh: Ekstra sambal',
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: priceCtrl,
              keyboardType: TextInputType.number,
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
              ],
              style: ecoText(size: 14.5, color: EcoColors.textDark),
              cursorColor: EcoColors.greenDeep,
              decoration: InputDecoration(
                labelText: 'Biaya tambahan (Rp)',
                labelStyle: ecoText(size: 14, color: EcoColors.text),
                prefixText: 'Rp ',
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(
              'Batal',
              style: ecoText(
                size: 14.5,
                weight: FontWeight.w700,
                color: EcoColors.text,
              ),
            ),
          ),
          TextButton(
            onPressed: () {
              final name = nameCtrl.text.trim();
              if (name.isEmpty) return;
              Navigator.of(ctx).pop(
                ProductOption(
                  id: 'opt-${DateTime.now().microsecondsSinceEpoch}',
                  name: name,
                  extraPrice: parseFormattedInt(priceCtrl.text),
                ),
              );
            },
            child: Text(
              'Tambah',
              style: ecoText(
                size: 14.5,
                weight: FontWeight.w700,
                color: EcoColors.greenDeep,
              ),
            ),
          ),
        ],
      ),
    );
    nameCtrl.dispose();
    priceCtrl.dispose();
    if (option != null && mounted) {
      setState(() => _options.add(option));
    }
  }

  void _save() {
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      setState(() => _tab = 0);
      showEcoSnack(context, 'Nama produk wajib diisi');
      return;
    }

    final state = EcoScope.read(context);
    final price = parseFormattedInt(_priceController.text);
    final costPrice = parseFormattedInt(_costController.text);
    final parsedStock = int.tryParse(_stockController.text.trim()) ?? 0;

    final saved = Product(
      id: widget.product?.id ?? 'p-${DateTime.now().microsecondsSinceEpoch}',
      name: name,
      sku: _skuController.text.trim(),
      category: _category,
      price: price,
      unit: _unit,
      stock: parsedStock,
      costPrice: costPrice,
      barcode: _barcodeController.text.trim(),
      isFeatured: _isFeatured,
      hasVariants: _hasVariants,
      wholesaleEnabled: _wholesaleEnabled,
      trackStock: _trackStock,
      options: List<ProductOption>.unmodifiable(_options),
    );

    if (_isEdit) {
      state.updateProduct(saved);
      Navigator.of(context).pop();
      showEcoSnack(context, 'Produk "$name" diperbarui');
    } else {
      state.addProduct(saved);
      Navigator.of(context).pop();
      showEcoSnack(context, 'Produk "$name" ditambahkan');
    }
  }

  @override
  Widget build(BuildContext context) {
    final subtitleText = _isEdit
        ? (_nameController.text.trim().isEmpty
            ? widget.product!.name
            : _nameController.text.trim())
        : null;

    return EcoScaffold(
      headerColor: EcoColors.header,
      bodyColor: Colors.white,
      bottomColor: Colors.white,
      header: Column(
        children: [
          EcoAppBar(
            title: _isEdit ? 'Ubah Produk' : 'Tambah Produk',
            subtitle: subtitleText,
            leading: EcoIconButton(
              icon: Icons.close_rounded,
              tooltip: 'Tutup',
              onTap: () => Navigator.of(context).maybePop(),
            ),
            actions: [
              if (_isEdit)
                EcoIconButton(
                  icon: Icons.delete_forever_rounded,
                  tooltip: 'Hapus produk',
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
              EcoTabItem(label: 'HARGA', icon: Icons.monetization_on_rounded),
              EcoTabItem(label: 'PILIHAN', icon: Icons.extension_rounded),
            ],
          ),
        ],
      ),
      bottom: Padding(
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
        child: EcoPillButton(
          label: _tab < 2 ? 'LANJUT' : 'SIMPAN',
          onTap: _tab < 2 ? () => setState(() => _tab += 1) : _save,
        ),
      ),
      body: IndexedStack(
        index: _tab,
        children: [
          _buildInfoTab(),
          _buildHargaTab(),
          _buildPilihanTab(),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Tab 0: INFO
  // ---------------------------------------------------------------------------
  Widget _buildInfoTab() {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(14, 16, 14, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const _FieldLabel('Nama Produk'),
          const SizedBox(height: 8),
          EcoOutlinedField(
            child: TextField(
              controller: _nameController,
              style: ecoText(size: 16, color: const Color(0xFF555555)),
              cursorColor: EcoColors.greenDeep,
              textInputAction: TextInputAction.next,
              decoration: InputDecoration(
                isCollapsed: true,
                border: InputBorder.none,
                hintText: 'Masukkan nama produk',
                hintStyle:
                    ecoText(size: 15.5, color: const Color(0xFFADADAD)),
              ),
            ),
          ),
          const SizedBox(height: 16),
          const _FieldLabel('Kategori'),
          const SizedBox(height: 8),
          EcoOutlinedField(
            onTap: _pickCategory,
            child: Row(
              children: [
                const Icon(
                  Icons.category_rounded,
                  size: 22,
                  color: Color(0xFF757575),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Text(
                    _category,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: ecoText(size: 16, color: const Color(0xFF666666)),
                  ),
                ),
                const Icon(
                  Icons.chevron_right_rounded,
                  size: 25,
                  color: Color(0xFF666666),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          EcoLabeledSwitchRow(
            label: 'Jadikan produk unggulan',
            value: _isFeatured,
            onChanged: (v) => setState(() => _isFeatured = v),
          ),
          const SizedBox(height: 6),
          EcoLabeledSwitchRow(
            label: 'Aktifkan produk varian',
            value: _hasVariants,
            onChanged: (v) => setState(() => _hasVariants = v),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              const Icon(
                Icons.description_rounded,
                size: 26,
                color: Color(0xFF5F5F5F),
              ),
              const SizedBox(width: 12),
              Text(
                'RINCIAN (OPSIONAL)',
                style: ecoText(
                  size: 19,
                  weight: FontWeight.w700,
                  color: const Color(0xFF5F5F5F),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          const _FieldLabel('Gambar'),
          const SizedBox(height: 10),
          Align(
            alignment: Alignment.centerLeft,
            child: Material(
              color: EcoColors.header,
              borderRadius: BorderRadius.circular(8),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: () => showEcoSnack(
                  context,
                  'Pilih gambar produk belum tersedia pada demo UI ini',
                ),
                child: const SizedBox(
                  width: 104,
                  height: 104,
                  child: Center(
                    child: Icon(
                      Icons.add_a_photo_rounded,
                      size: 34,
                      color: EcoColors.greenDeep,
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 18),
          const _FieldLabel('SKU'),
          const SizedBox(height: 8),
          EcoOutlinedField(
            child: TextField(
              controller: _skuController,
              style: ecoText(size: 16, color: const Color(0xFF555555)),
              cursorColor: EcoColors.greenDeep,
              textCapitalization: TextCapitalization.characters,
              textInputAction: TextInputAction.next,
              decoration: const InputDecoration(
                isCollapsed: true,
                border: InputBorder.none,
              ),
            ),
          ),
          const SizedBox(height: 16),
          const _FieldLabel('Barcode'),
          const SizedBox(height: 8),
          EcoOutlinedField(
            padding: const EdgeInsets.only(left: 16, right: 12),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _barcodeController,
                    style: ecoText(size: 16, color: const Color(0xFF555555)),
                    cursorColor: EcoColors.greenDeep,
                    decoration: const InputDecoration(
                      isCollapsed: true,
                      border: InputBorder.none,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: () => showEcoSnack(
                    context,
                    'Pindai barcode belum tersedia pada demo UI ini',
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 4,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.qr_code_scanner_rounded,
                          size: 20,
                          color: Color(0xFF7FD075),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          'Pindai',
                          style: ecoText(
                            size: 14.5,
                            weight: FontWeight.w700,
                            color: const Color(0xFF7FD075),
                          ),
                        ),
                      ],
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

  // ---------------------------------------------------------------------------
  // Tab 1: HARGA
  // ---------------------------------------------------------------------------
  Widget _buildHargaTab() {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(14, 16, 14, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                flex: 62,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const _FieldLabel('Harga Jual'),
                    const SizedBox(height: 8),
                    EcoOutlinedField(
                      child: Row(
                        children: [
                          Text(
                            'Rp',
                            style: ecoText(
                              size: 16,
                              weight: FontWeight.w700,
                              color: const Color(0xFF555555),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: TextField(
                              controller: _priceController,
                              keyboardType: TextInputType.number,
                              inputFormatters: [
                                FilteringTextInputFormatter.allow(
                                  RegExp(r'[0-9.]'),
                                ),
                              ],
                              style: ecoText(
                                size: 16,
                                color: const Color(0xFF555555),
                              ),
                              cursorColor: EcoColors.greenDeep,
                              decoration: const InputDecoration(
                                isCollapsed: true,
                                border: InputBorder.none,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.only(left: 14, top: 8),
                      child: Text(
                        'Harga per $_unit',
                        style: ecoText(
                          size: 13.5,
                          color: const Color(0xFF666666),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 38,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const _FieldLabel('Satuan'),
                    const SizedBox(height: 8),
                    EcoOutlinedField(
                      onTap: _pickUnit,
                      padding: const EdgeInsets.only(left: 16, right: 10),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              _unit,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: ecoText(
                                size: 16,
                                color: const Color(0xFF555555),
                              ),
                            ),
                          ),
                          const Icon(
                            Icons.chevron_right_rounded,
                            size: 24,
                            color: Color(0xFF666666),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          const _FieldLabel('Harga Modal (Opsional)'),
          const SizedBox(height: 8),
          EcoOutlinedField(
            child: Row(
              children: [
                Text(
                  'Rp',
                  style: ecoText(
                    size: 16,
                    weight: FontWeight.w700,
                    color: const Color(0xFF555555),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextField(
                    controller: _costController,
                    keyboardType: TextInputType.number,
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
                    ],
                    style: ecoText(size: 16, color: const Color(0xFF555555)),
                    cursorColor: EcoColors.greenDeep,
                    decoration: const InputDecoration(
                      isCollapsed: true,
                      border: InputBorder.none,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(left: 14, top: 8),
            child: Text(
              'Harga per $_unit',
              style: ecoText(size: 13.5, color: const Color(0xFF666666)),
            ),
          ),
          const SizedBox(height: 18),
          EcoLabeledSwitchRow(
            label: 'Harga Grosir',
            value: _wholesaleEnabled,
            onChanged: (v) => setState(() => _wholesaleEnabled = v),
          ),
          const SizedBox(height: 6),
          EcoLabeledSwitchRow(
            label: 'Aktifkan perhitungan stok',
            value: _trackStock,
            onChanged: (v) => setState(() => _trackStock = v),
          ),
          if (_trackStock) ...[
            const SizedBox(height: 14),
            const _FieldLabel('Stok'),
            const SizedBox(height: 8),
            EcoOutlinedField(
              child: TextField(
                controller: _stockController,
                keyboardType: const TextInputType.numberWithOptions(
                  signed: true,
                ),
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp(r'-?[0-9]*')),
                ],
                style: ecoText(size: 16, color: const Color(0xFF555555)),
                cursorColor: EcoColors.greenDeep,
                decoration: const InputDecoration(
                  isCollapsed: true,
                  border: InputBorder.none,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Tab 2: PILIHAN
  // ---------------------------------------------------------------------------
  Widget _buildPilihanTab() {
    return Column(
      children: [
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(14, 16, 14, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Material(
                  color: EcoColors.blue,
                  borderRadius: BorderRadius.circular(16),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: _addOption,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 20,
                        vertical: 16,
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.add_box_rounded,
                            size: 24,
                            color: EcoColors.blueDark,
                          ),
                          const SizedBox(width: 16),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Pilihan Baru',
                                  style: ecoText(
                                    size: 17,
                                    weight: FontWeight.w700,
                                    color: EcoColors.blueDark,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  'Tambah pilihan untuk produk ini',
                                  style: ecoText(
                                    size: 13.5,
                                    color: EcoColors.blueDark,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                if (_options.isNotEmpty) ...[
                  const SizedBox(height: 14),
                  for (var i = 0; i < _options.length; i++) ...[
                    Container(
                      padding: const EdgeInsets.fromLTRB(14, 10, 6, 10),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: const Color(0xFFE6E6E6)),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  _options[i].name,
                                  style: ecoText(
                                    size: 15,
                                    weight: FontWeight.w700,
                                    color: const Color(0xFF555555),
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '+${formatRupiah(_options[i].extraPrice)}',
                                  style: ecoText(
                                    size: 13,
                                    color: EcoColors.cyan,
                                    weight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          EcoIconButton(
                            icon: Icons.delete_forever_rounded,
                            size: 22,
                            color: const Color(0xFF8A8A8A),
                            boxSize: 40,
                            tooltip: 'Hapus pilihan',
                            onTap: () => setState(() => _options.removeAt(i)),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),
                  ],
                ],
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: EcoColors.greenPale,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Padding(
                  padding: EdgeInsets.only(top: 2),
                  child: Icon(
                    Icons.live_help_rounded,
                    size: 38,
                    color: Color(0xFF2E5E2A),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Penggunaan Pilihan',
                        style: ecoText(
                          size: 17.5,
                          weight: FontWeight.w700,
                          color: const Color(0xFF2E5E2A),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Ingin kenakan biaya lebih untuk ekstra sambal? Buat pilihan baru untuk menambahkan biaya tambahan.',
                        style: ecoText(
                          size: 13.5,
                          color: const Color(0xFF3E6A39),
                          height: 1.35,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _FieldLabel extends StatelessWidget {
  const _FieldLabel(this.text);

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

class _CategoryPickTile extends StatelessWidget {
  const _CategoryPickTile({
    required this.name,
    required this.color,
    required this.selected,
    required this.onTap,
  });

  final String name;
  final Color color;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      dense: true,
      contentPadding: EdgeInsets.zero,
      leading: Container(
        width: 18,
        height: 18,
        decoration: BoxDecoration(color: color, shape: BoxShape.circle),
      ),
      title: Text(
        name,
        style: ecoText(
          size: 15,
          weight: selected ? FontWeight.w700 : FontWeight.w400,
          color: EcoColors.textDark,
        ),
      ),
      trailing: selected
          ? const Icon(Icons.check_rounded, color: EcoColors.greenDeep)
          : null,
      onTap: onTap,
    );
  }
}
