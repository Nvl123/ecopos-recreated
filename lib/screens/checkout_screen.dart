import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../domain/numbering_generator.dart';
import '../domain/pricing_calculator.dart';
import '../models.dart';
import '../state.dart';
import '../theme.dart';
import '../utils/format.dart';
import '../widgets/common.dart';
import 'success_screen.dart';

/// Rincian / checkout screen with Produk, Rincian, and Pembayaran tabs.
class CheckoutScreen extends StatefulWidget {
  const CheckoutScreen({super.key});

  @override
  State<CheckoutScreen> createState() => _CheckoutScreenState();
}

class _CheckoutScreenState extends State<CheckoutScreen> {
  int _tab = 0;
  final TextEditingController _noteController = TextEditingController();
  final TextEditingController _invoiceController = TextEditingController();
  late final TextEditingController _paidController;
  late int _paid;
  bool _initialized = false;
  bool _printNote = true;
  bool _manualInvoice = false;
  bool _scheduleEnabled = false;
  bool _submitting = false;
  bool _paidManuallyEdited = false;
  String _customer = 'Tidak ada';
  String _method = 'Cash';

  // Opt-in checkout adjustments (computed via PricingCalculator).
  DiscountItem? _selectedDiscount;
  bool _shippingApplied = false;
  int _shippingFeeOverride = 0;
  bool _serviceApplied = false;
  int _serviceFeePercentOverride = 0;
  bool _taxApplied = false;
  int _taxPercentOverride = 0;

  static const List<int> _percents = [0, 25, 50, 100];
  static const List<String> _customers = [
    'Tidak ada',
    'Pelanggan Umum',
    'Ibu Sari',
    'Pak Bardi',
  ];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_initialized) {
      _initialized = true;
      final state = EcoScope.read(context);
      final total = state.cartTotal;
      _paid = total;
      _paidController = TextEditingController(text: formatNumber(total));
      _noteController.text = state.cartNote;
      _customer = state.cartCustomer;
    }
  }

  @override
  void dispose() {
    _noteController.dispose();
    _invoiceController.dispose();
    _paidController.dispose();
    super.dispose();
  }

  void _setPaid(int value, {bool manual = true}) {
    setState(() {
      if (manual) _paidManuallyEdited = true;
      _paid = value;
      _paidController.text = formatNumber(value);
      _paidController.selection = TextSelection.collapsed(
        offset: _paidController.text.length,
      );
    });
  }

  PricingBreakdown _computePricing(EcoState state) {
    return PricingCalculator.calculate(
      PricingInput(
        items: state.cart,
        discount: _selectedDiscount,
        shippingFee: _shippingApplied ? _shippingFeeOverride : 0,
        serviceFeePercent: _serviceApplied ? _serviceFeePercentOverride : 0,
        taxPercent: _taxApplied ? _taxPercentOverride : 0,
        includeShippingInTax: state.includeShippingInTax,
        includeServiceInTax: state.includeServiceInTax,
        taxInclusive: state.taxInclusive,
        countTaxAsIncome: state.countTaxAsIncome,
      ),
    );
  }

  void _syncPaidToTotalIfAuto(EcoState state) {
    if (_paidManuallyEdited) return;
    final nextTotal = _computePricing(state).grandTotal;
    _paid = nextTotal;
    _paidController.text = formatNumber(nextTotal);
    _paidController.selection = TextSelection.collapsed(
      offset: _paidController.text.length,
    );
  }

  Future<void> _editShipping(EcoState state) async {
    final initial = _shippingApplied ? _shippingFeeOverride : state.shippingFee;
    final result = await showModalBottomSheet<int?>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _NumericAdjustmentSheet(
        title: 'Biaya Pengiriman',
        label: 'Nominal pengiriman',
        initialValue: initial,
        prefixText: 'Rp ',
        hasActiveValue: _shippingApplied,
      ),
    );
    if (result == null || !mounted) return;
    setState(() {
      if (result < 0) {
        _shippingApplied = false;
        _shippingFeeOverride = 0;
      } else {
        _shippingApplied = result > 0;
        _shippingFeeOverride = result;
      }
      _syncPaidToTotalIfAuto(state);
    });
  }

  Future<void> _editService(EcoState state) async {
    final initial =
        _serviceApplied ? _serviceFeePercentOverride : state.serviceFeePercent;
    final result = await showModalBottomSheet<int?>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _NumericAdjustmentSheet(
        title: 'Biaya Layanan',
        label: 'Persentase layanan',
        initialValue: initial,
        suffixText: '%',
        maxValue: 100,
        hasActiveValue: _serviceApplied,
      ),
    );
    if (result == null || !mounted) return;
    setState(() {
      if (result <= 0) {
        _serviceApplied = false;
        _serviceFeePercentOverride = 0;
      } else {
        _serviceApplied = true;
        _serviceFeePercentOverride = result.clamp(0, 100);
      }
      _syncPaidToTotalIfAuto(state);
    });
  }

  Future<void> _editTax(EcoState state) async {
    final initial = _taxApplied ? _taxPercentOverride : state.taxPercent;
    final modeLabel = state.taxInclusive ? 'Inklusif' : 'Eksklusif';
    final result = await showModalBottomSheet<int?>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _NumericAdjustmentSheet(
        title: state.taxName,
        label: 'Persentase ${state.taxName}',
        helperText: 'Mode: $modeLabel (ubah di Pengaturan > Perhitungan Biaya)',
        initialValue: initial,
        suffixText: '%',
        maxValue: 100,
        hasActiveValue: _taxApplied,
      ),
    );
    if (result == null || !mounted) return;
    setState(() {
      if (result <= 0) {
        _taxApplied = false;
        _taxPercentOverride = 0;
      } else {
        _taxApplied = true;
        _taxPercentOverride = result.clamp(0, 100);
      }
      _syncPaidToTotalIfAuto(state);
    });
  }

  Future<void> _pickDiscount(EcoState state) async {
    final result = await showModalBottomSheet<_DiscountSelection>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _DiscountPickerSheet(
        discounts: state.discounts,
        selected: _selectedDiscount,
      ),
    );
    if (result == null || !mounted) return;
    setState(() {
      _selectedDiscount = result.discount;
      _syncPaidToTotalIfAuto(state);
    });
  }

  Future<void> _pickMethod() async {
    final methods = EcoScope.read(context).paymentMethods;
    final picked = await _pickFromList(
      title: 'Jenis Pembayaran',
      options: methods,
      selected: _method,
    );
    if (picked != null && mounted) setState(() => _method = picked);
  }

  Future<void> _pickCustomer() async {
    final picked = await _pickFromList(
      title: 'Pelanggan',
      options: _customers,
      selected: _customer,
    );
    if (picked != null && mounted) setState(() => _customer = picked);
  }

  Future<String?> _pickFromList({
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
                    size: 14.5,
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

  void _saveDraft() {
    final state = EcoScope.read(context);
    if (!state.hasCartItems) {
      showEcoSnack(context, 'Keranjang masih kosong');
      return;
    }
    final draft = state.saveCartAsDraft(
      note: _noteController.text.trim(),
      customer: _customer,
    );
    if (draft == null) return;
    Navigator.of(context).popUntil((route) => route.isFirst);
    showEcoSnack(context, 'Draft "${draft.label}" disimpan');
  }

  void _pay() {
    if (_submitting) return;
    final state = EcoScope.read(context);
    if (!state.hasCartItems) {
      showEcoSnack(context, 'Keranjang masih kosong');
      return;
    }
    final pricing = _computePricing(state);
    setState(() => _submitting = true);
    final trx = state.addTransaction(
      paid: _paid,
      method: _method,
      note: _noteController.text.trim(),
      printNote: _printNote,
      customer: _customer,
      manualInvoice: _manualInvoice ? _invoiceController.text : null,
      pricing: pricing,
    );
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute<void>(builder: (_) => SuccessScreen(transaction: trx)),
      (route) => route.isFirst,
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = EcoScope.of(context);
    final pricing = _computePricing(state);
    final total = pricing.grandTotal;

    return EcoScaffold(
      header: ColoredBox(
        color: EcoColors.header,
        child: Column(
          children: [
            EcoAppBar(
              title: 'Rincian',
              leading: EcoIconButton(
                icon: Icons.arrow_back_rounded,
                tooltip: 'Kembali',
                onTap: () => Navigator.of(context).maybePop(),
              ),
              actions: [
                EcoIconButton(
                  icon: Icons.save_rounded,
                  tooltip: 'Simpan draft',
                  onTap: _saveDraft,
                ),
              ],
            ),
            EcoTabBar(
              selected: _tab,
              onChanged: (index) => setState(() => _tab = index),
              items: const [
                EcoTabItem(label: 'PRODUK', icon: Icons.inventory_2_rounded),
                EcoTabItem(label: 'RINCIAN', icon: Icons.description_rounded),
                EcoTabItem(
                  label: 'PEMBAYARAN',
                  icon: Icons.credit_card_rounded,
                ),
              ],
            ),
          ],
        ),
      ),
      bottom: Padding(
        padding: const EdgeInsets.fromLTRB(14, 8, 14, 12),
        child: EcoPillButton(
          label: _paid >= total ? 'BAYAR LUNAS' : 'BAYAR SEBAGIAN',
          onTap: state.hasCartItems ? _pay : null,
        ),
      ),
      body: !state.hasCartItems
          ? EcoEmptyPlaceholder(
              icon: Icons.remove_shopping_cart_rounded,
              title: 'Keranjang kosong',
              message: 'Tambahkan produk terlebih dahulu untuk membuat transaksi.',
              action: TextButton(
                onPressed: () => Navigator.of(context).maybePop(),
                child: Text(
                  'Kembali',
                  style: ecoText(
                    size: 14.5,
                    weight: FontWeight.w700,
                    color: EcoColors.greenDeep,
                  ),
                ),
              ),
            )
          : IndexedStack(
              index: _tab,
              children: [
                _buildProdukTab(state, pricing),
                _buildRincianTab(state),
                _buildPembayaranTab(total),
              ],
            ),
    );
  }

  // ---------------------------------------------------------------------------
  // Tab 1: Produk
  // ---------------------------------------------------------------------------
  Widget _buildProdukTab(EcoState state, PricingBreakdown pricing) {
    final items = state.cart;
    final discountActive = pricing.discountAmount > 0;
    final shippingActive = pricing.shippingFee > 0;
    final serviceActive = pricing.serviceFee > 0;
    final taxActive = pricing.taxAmount > 0;
    final taxLabel = pricing.taxInclusive
        ? '${state.taxName} (${pricing.taxPercent}%, Inklusif)'
        : '${state.taxName} (${pricing.taxPercent}%)';

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(14, 11, 14, 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(12, 13, 12, 14),
            decoration: BoxDecoration(
              color: EcoColors.beige,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: EcoColors.beigeBorder, width: 0.8),
            ),
            child: Column(
              children: [
                for (var i = 0; i < items.length; i++)
                  Padding(
                    padding: EdgeInsets.only(bottom: i == items.length - 1 ? 0 : 11),
                    child: _CheckoutItemRow(item: items[i]),
                  ),
                const SizedBox(height: 6),
                const DashedDivider(color: Color(0xFFC4B1A2)),
                const SizedBox(height: 12),
                _TotalRow(
                  label: 'Subtotal',
                  value: formatRupiah(pricing.subtotal),
                  labelSize: 15.5,
                  valueSize: 15.5,
                  labelWeight: FontWeight.w400,
                  valueWeight: FontWeight.w700,
                ),
                if (discountActive) ...[
                  const SizedBox(height: 8),
                  _TotalRow(
                    label: _selectedDiscount?.name.isNotEmpty == true
                        ? 'Diskon (${_selectedDiscount!.name})'
                        : 'Diskon',
                    value: '-${formatRupiah(pricing.discountAmount)}',
                    labelSize: 14,
                    valueSize: 14,
                    labelWeight: FontWeight.w400,
                    valueWeight: FontWeight.w700,
                  ),
                ],
                if (shippingActive) ...[
                  const SizedBox(height: 8),
                  _TotalRow(
                    label: 'Pengiriman',
                    value: formatRupiah(pricing.shippingFee),
                    labelSize: 14,
                    valueSize: 14,
                    labelWeight: FontWeight.w400,
                    valueWeight: FontWeight.w700,
                  ),
                ],
                if (serviceActive) ...[
                  const SizedBox(height: 8),
                  _TotalRow(
                    label: 'Layanan (${pricing.serviceFeePercent}%)',
                    value: formatRupiah(pricing.serviceFee),
                    labelSize: 14,
                    valueSize: 14,
                    labelWeight: FontWeight.w400,
                    valueWeight: FontWeight.w700,
                  ),
                ],
                if (taxActive) ...[
                  const SizedBox(height: 8),
                  _TotalRow(
                    label: taxLabel,
                    value: formatRupiah(pricing.taxAmount),
                    labelSize: 14,
                    valueSize: 14,
                    labelWeight: FontWeight.w400,
                    valueWeight: FontWeight.w700,
                  ),
                ],
                const SizedBox(height: 12),
                _TotalRow(
                  label: 'Total Akhir',
                  value: formatRupiah(pricing.grandTotal),
                  labelSize: 18.5,
                  valueSize: 20,
                  labelWeight: FontWeight.w400,
                  valueWeight: FontWeight.w700,
                ),
              ],
            ),
          ),
          const SizedBox(height: 42),
          EcoActionRow(
            children: [
              EcoActionTile(
                icon: Icons.local_shipping_rounded,
                label: 'Pengiriman',
                labelSize: 14.5,
                iconColor: shippingActive
                    ? EcoColors.greenDeep
                    : const Color(0xFF757575),
                labelColor: shippingActive
                    ? EcoColors.greenDeep
                    : const Color(0xFF757575),
                onTap: () => _editShipping(state),
              ),
              EcoActionTile(
                icon: Icons.local_offer_rounded,
                label: 'Diskon',
                labelSize: 14.5,
                iconColor: discountActive
                    ? EcoColors.greenDeep
                    : const Color(0xFF757575),
                labelColor: discountActive
                    ? EcoColors.greenDeep
                    : const Color(0xFF757575),
                onTap: () => _pickDiscount(state),
              ),
              EcoActionTile(
                icon: Icons.volunteer_activism_rounded,
                label: 'Layanan',
                labelSize: 14.5,
                iconColor: serviceActive
                    ? EcoColors.greenDeep
                    : const Color(0xFF757575),
                labelColor: serviceActive
                    ? EcoColors.greenDeep
                    : const Color(0xFF757575),
                onTap: () => _editService(state),
              ),
              EcoActionTile(
                icon: Icons.account_balance_rounded,
                label: 'Pajak',
                labelSize: 14.5,
                iconColor:
                    taxActive ? EcoColors.greenDeep : const Color(0xFF757575),
                labelColor:
                    taxActive ? EcoColors.greenDeep : const Color(0xFF757575),
                onTap: () => _editTax(state),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Tab 2: Rincian
  // ---------------------------------------------------------------------------
  Widget _buildRincianTab(EcoState state) {
    final now = DateTime.now();
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _LabeledSwitchRow(
            label: 'Atur tanggal dan waktu',
            value: _scheduleEnabled,
            onChanged: (value) => setState(() => _scheduleEnabled = value),
          ),
          if (_scheduleEnabled)
            Padding(
              padding: const EdgeInsets.only(top: 4, bottom: 4),
              child: _OutlinedField(
                child: Row(
                  children: [
                    const Icon(
                      Icons.event_rounded,
                      size: 22,
                      color: Color(0xFF757575),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        '${formatTanggal(now)} · ${formatJamMenit(now)}',
                        style: ecoText(size: 14.5, color: EcoColors.text),
                      ),
                    ),
                    Text(
                      'Ubah',
                      style: ecoText(
                        size: 13,
                        weight: FontWeight.w700,
                        color: EcoColors.greenDeep,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          const SizedBox(height: 5),
          Text(
            'Catatan (Opsional)',
            style: ecoText(
              size: 15,
              weight: FontWeight.w700,
              color: const Color(0xFF666666),
            ),
          ),
          const SizedBox(height: 6),
          _OutlinedField(
            child: Row(
              children: [
                const Icon(
                  Icons.sticky_note_2_rounded,
                  size: 22,
                  color: Color(0xFF757575),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextField(
                    controller: _noteController,
                    style: ecoText(size: 15, color: EcoColors.textDark),
                    cursorColor: EcoColors.greenDeep,
                    textInputAction: TextInputAction.done,
                    decoration: const InputDecoration(
                      isCollapsed: true,
                      border: InputBorder.none,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => setState(() => _printNote = !_printNote),
            child: Row(
              children: [
                _RoundCheckbox(value: _printNote),
                const SizedBox(width: 11),
                Text(
                  'Cetak catatan pada struk',
                  style: ecoText(
                    size: 13.5,
                    weight: FontWeight.w700,
                    color: const Color(0xFF5F6F8C),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 17),
          Text(
            'Pelanggan',
            style: ecoText(
              size: 15,
              weight: FontWeight.w700,
              color: const Color(0xFF666666),
            ),
          ),
          const SizedBox(height: 6),
          _OutlinedField(
            onTap: _pickCustomer,
            child: Row(
              children: [
                const Icon(
                  Icons.person_rounded,
                  size: 22,
                  color: Color(0xFF757575),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    _customer,
                    style: ecoText(size: 16, color: EcoColors.text),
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
          const SizedBox(height: 15),
          _LabeledSwitchRow(
            label: 'Nomor invoice manual',
            value: _manualInvoice,
            onChanged: (value) => setState(() => _manualInvoice = value),
          ),
          if (_manualInvoice) ...[
            const SizedBox(height: 4),
            _OutlinedField(
              child: TextField(
                controller: _invoiceController,
                style: ecoText(size: 14.5, color: EcoColors.textDark),
                cursorColor: EcoColors.greenDeep,
                textCapitalization: TextCapitalization.characters,
                decoration: InputDecoration(
                  isCollapsed: true,
                  border: InputBorder.none,
                  hintText: 'IN/20261227/TXK-XXX',
                  hintStyle:
                      ecoText(size: 14.5, color: const Color(0xFFADADAD)),
                ),
              ),
            ),
          ],
          const SizedBox(height: 14),
          Text(
            'Nomor Antrian',
            style: ecoText(
              size: 15,
              weight: FontWeight.w700,
              color: const Color(0xFF666666),
            ),
          ),
          const SizedBox(height: 7),
          Text(
            state.queueEnabled
                ? QueueNumberScheduler.formatQueueNumber(
                    state.previewNextQueueNumber(),
                  )
                : '-',
            style: ecoText(size: 15, color: EcoColors.text),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Tab 3: Pembayaran
  // ---------------------------------------------------------------------------
  Widget _buildPembayaranTab(int total) {
    final change = _paid > total ? _paid - total : 0;
    final isUnpaid = _paid < total;
    final remaining = isUnpaid ? total - _paid : 0;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(14, 17, 14, 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
            decoration: BoxDecoration(
              color: EcoColors.beige,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: EcoColors.beigeBorder, width: 0.8),
            ),
            child: Column(
              children: [
                _TotalRow(
                  label: 'Total Akhir',
                  value: formatRupiah(total),
                  labelSize: 14.5,
                  valueSize: 14.5,
                  labelWeight: FontWeight.w400,
                  valueWeight: FontWeight.w700,
                ),
                const SizedBox(height: 14),
                _TotalRow(
                  label: 'Pembayaran',
                  value: formatRupiah(_paid),
                  labelSize: 14.5,
                  valueSize: 14.5,
                  labelWeight: FontWeight.w400,
                  valueWeight: FontWeight.w700,
                ),
                if (isUnpaid) ...[
                  const SizedBox(height: 14),
                  _TotalRow(
                    label: 'Sisa Tagihan',
                    value: formatRupiah(remaining),
                    labelSize: 14.5,
                    valueSize: 14.5,
                    labelWeight: FontWeight.w400,
                    valueWeight: FontWeight.w700,
                  ),
                ],
                const SizedBox(height: 14),
                _TotalRow(
                  label: 'Kembali',
                  value: formatRupiah(change),
                  labelSize: 14.5,
                  valueSize: 14.5,
                  labelWeight: FontWeight.w400,
                  valueWeight: FontWeight.w700,
                ),
                const SizedBox(height: 14),
                _TotalRow(
                  label: 'Status',
                  value: isUnpaid ? 'BELUM LUNAS' : 'LUNAS',
                  labelSize: 14.5,
                  valueSize: 14.5,
                  labelWeight: FontWeight.w400,
                  valueWeight: FontWeight.w700,
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Text(
            'Jenis Pembayaran',
            style: ecoText(
              size: 15,
              weight: FontWeight.w700,
              color: const Color(0xFF666666),
            ),
          ),
          const SizedBox(height: 8),
          _OutlinedField(
            onTap: _pickMethod,
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    _method,
                    style: ecoText(size: 16, color: EcoColors.text),
                  ),
                ),
                const Icon(
                  Icons.keyboard_arrow_down_rounded,
                  size: 26,
                  color: Color(0xFF666666),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Text(
            'Total Dibayar',
            style: ecoText(
              size: 15,
              weight: FontWeight.w700,
              color: const Color(0xFF666666),
            ),
          ),
          const SizedBox(height: 8),
          _OutlinedField(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Text(
                  'Rp',
                  style: ecoText(
                    size: 16,
                    weight: FontWeight.w700,
                    color: EcoColors.text,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextField(
                    controller: _paidController,
                    keyboardType: TextInputType.number,
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
                      LengthLimitingTextInputFormatter(13),
                    ],
                    onChanged: (value) {
                      setState(() {
                        _paidManuallyEdited = true;
                        _paid = parseFormattedInt(value);
                      });
                    },
                    style: ecoText(size: 16, color: EcoColors.text),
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
          const SizedBox(height: 12),
          Row(
            children: [
              for (var i = 0; i < _percents.length; i++) ...[
                if (i > 0) const SizedBox(width: 9),
                Expanded(
                  child: _PercentButton(
                    label: '${_percents[i]}%',
                    onTap: () {
                      final percent = _percents[i];
                      final value = percent == 100
                          ? total
                          : (total * percent / 100).round();
                      _setPaid(value, manual: percent != 100);
                    },
                  ),
                ),
              ],
            ],
          ),
          if (isUnpaid) ...[
            const SizedBox(height: 12),
            Text(
              'Pembayaran kurang dari Total Akhir akan disimpan sebagai transaksi Belum Lunas (kasbon/DP).',
              style: ecoText(size: 12, color: EcoColors.textSoft, height: 1.3),
            ),
          ],
        ],
      ),
    );
  }
}

class _CheckoutItemRow extends StatelessWidget {
  const _CheckoutItemRow({required this.item});

  final CartItem item;

  @override
  Widget build(BuildContext context) {
    const brown = EcoColors.brown;
    final useDecimal = EcoScope.of(context).useDecimal;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                item.displayName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: ecoText(
                  size: 14.2,
                  weight: FontWeight.w700,
                  color: brown,
                  height: 1.15,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                '${item.product.category} \u00B7 ${formatRupiah(item.unitPrice, useDecimal: useDecimal)}${item.isWholesaleApplied ? ' (Grosir)' : ''}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: ecoText(
                  size: 12.2,
                  color: brown.withValues(alpha: 0.95),
                  height: 1.15,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 2),
        SizedBox(
          width: 50,
          child: Padding(
            padding: const EdgeInsets.only(top: 1),
            child: Text(
              item.qtyLabel,
              textAlign: TextAlign.center,
              style: ecoText(
                size: 13.5,
                weight: FontWeight.w700,
                color: brown,
                height: 1.15,
              ),
            ),
          ),
        ),
        const SizedBox(width: 2),
        SizedBox(
          width: 88,
          child: Padding(
            padding: const EdgeInsets.only(top: 1),
            child: Text(
              formatRupiah(item.subtotal),
              textAlign: TextAlign.right,
              style: ecoText(
                size: 14.2,
                weight: FontWeight.w700,
                color: brown,
                height: 1.15,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _TotalRow extends StatelessWidget {
  const _TotalRow({
    required this.label,
    required this.value,
    required this.labelSize,
    required this.valueSize,
    required this.labelWeight,
    required this.valueWeight,
  });

  final String label;
  final String value;
  final double labelSize;
  final double valueSize;
  final FontWeight labelWeight;
  final FontWeight valueWeight;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: Text(
            label,
            style: ecoText(
              size: labelSize,
              weight: labelWeight,
              color: EcoColors.brown,
              height: 1.12,
            ),
          ),
        ),
        const SizedBox(width: 8),
        Text(
          value,
          style: ecoText(
            size: valueSize,
            weight: valueWeight,
            color: EcoColors.brown,
            height: 1.12,
          ),
        ),
      ],
    );
  }
}

class _OutlinedField extends StatelessWidget {
  const _OutlinedField({required this.child, this.onTap});

  final Widget child;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final content = Container(
      height: 47,
      padding: const EdgeInsets.symmetric(horizontal: 14),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: const Color(0xFFC6C6C6), width: 1.1),
      ),
      child: child,
    );
    if (onTap == null) return content;
    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(24),
      clipBehavior: Clip.antiAlias,
      child: InkWell(onTap: onTap, child: content),
    );
  }
}

class _RoundCheckbox extends StatelessWidget {
  const _RoundCheckbox({required this.value});

  final bool value;

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 140),
      width: 22,
      height: 22,
      decoration: BoxDecoration(
        color: value ? EcoColors.blue : Colors.transparent,
        shape: BoxShape.circle,
        border: Border.all(
          color: value ? EcoColors.blue : const Color(0xFF9FB3DD),
          width: 1.6,
        ),
      ),
      alignment: Alignment.center,
      child: value
          ? const Icon(Icons.check_rounded, size: 16, color: Colors.white)
          : null,
    );
  }
}

class _LabeledSwitchRow extends StatelessWidget {
  const _LabeledSwitchRow({
    required this.label,
    required this.value,
    required this.onChanged,
  });

  final String label;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 34,
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: ecoText(
                size: 15,
                weight: FontWeight.w700,
                color: const Color(0xFF666666),
              ),
            ),
          ),
          EcoSwitch(value: value, onChanged: onChanged),
        ],
      ),
    );
  }
}

class _PercentButton extends StatelessWidget {
  const _PercentButton({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: EcoColors.header,
      borderRadius: BorderRadius.circular(6),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Container(
          height: 32,
          alignment: Alignment.center,
          child: Text(
            label,
            style: ecoText(
              size: 14.5,
              weight: FontWeight.w700,
              color: const Color(0xFF285623),
            ),
          ),
        ),
      ),
    );
  }
}

class _NumericAdjustmentSheet extends StatefulWidget {
  const _NumericAdjustmentSheet({
    required this.title,
    required this.label,
    required this.initialValue,
    this.helperText,
    this.prefixText,
    this.suffixText,
    this.maxValue,
    this.hasActiveValue = false,
  });

  final String title;
  final String label;
  final String? helperText;
  final int initialValue;
  final String? prefixText;
  final String? suffixText;
  final int? maxValue;
  final bool hasActiveValue;

  @override
  State<_NumericAdjustmentSheet> createState() =>
      _NumericAdjustmentSheetState();
}

class _NumericAdjustmentSheetState extends State<_NumericAdjustmentSheet> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(
      text: widget.initialValue > 0 ? widget.initialValue.toString() : '',
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _apply() {
    var value = parseFormattedInt(_controller.text);
    final max = widget.maxValue;
    if (max != null && value > max) value = max;
    Navigator.of(context).pop(value);
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: EcoSheetShell(
        padding: const EdgeInsets.fromLTRB(18, 4, 18, 18),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                widget.title,
                style: ecoText(
                  size: 17.5,
                  weight: FontWeight.w700,
                  color: const Color(0xFF4D4D4D),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                widget.label,
                style: ecoText(
                  size: 13.5,
                  weight: FontWeight.w700,
                  color: const Color(0xFF666666),
                ),
              ),
              const SizedBox(height: 8),
              _OutlinedField(
                child: Row(
                  children: [
                    if (widget.prefixText != null) ...[
                      Text(
                        widget.prefixText!,
                        style: ecoText(
                          size: 15,
                          weight: FontWeight.w700,
                          color: EcoColors.text,
                        ),
                      ),
                    ],
                    Expanded(
                      child: TextField(
                        controller: _controller,
                        autofocus: true,
                        keyboardType: TextInputType.number,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                        ],
                        style: ecoText(size: 15.5, color: EcoColors.textDark),
                        cursorColor: EcoColors.greenDeep,
                        decoration: const InputDecoration(
                          isCollapsed: true,
                          border: InputBorder.none,
                          hintText: '0',
                        ),
                      ),
                    ),
                    if (widget.suffixText != null)
                      Text(
                        widget.suffixText!,
                        style: ecoText(
                          size: 15,
                          weight: FontWeight.w700,
                          color: EcoColors.text,
                        ),
                      ),
                  ],
                ),
              ),
              if (widget.helperText != null) ...[
                const SizedBox(height: 8),
                Text(
                  widget.helperText!,
                  style: ecoText(size: 12, color: EcoColors.textSoft),
                ),
              ],
              const SizedBox(height: 16),
              Row(
                children: [
                  if (widget.hasActiveValue) ...[
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => Navigator.of(context).pop(-1),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: const Color(0xFFB33F3F),
                          side: const BorderSide(color: Color(0xFFE0B4B4)),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(24),
                          ),
                          padding: const EdgeInsets.symmetric(vertical: 12),
                        ),
                        child: Text(
                          'HAPUS',
                          style: ecoText(
                            size: 13.5,
                            weight: FontWeight.w700,
                            color: const Color(0xFFB33F3F),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                  ],
                  Expanded(
                    child: EcoPillButton(
                      label: 'TERAPKAN',
                      height: 44,
                      onTap: _apply,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DiscountSelection {
  const _DiscountSelection(this.discount);

  final DiscountItem? discount;
}

class _DiscountPickerSheet extends StatefulWidget {
  const _DiscountPickerSheet({
    required this.discounts,
    required this.selected,
  });

  final List<DiscountItem> discounts;
  final DiscountItem? selected;

  @override
  State<_DiscountPickerSheet> createState() => _DiscountPickerSheetState();
}

class _DiscountPickerSheetState extends State<_DiscountPickerSheet> {
  late final TextEditingController _manualController;
  bool _manualIsPercent = false;

  @override
  void initState() {
    super.initState();
    final sel = widget.selected;
    final isManual = sel != null && sel.id == 'manual-checkout-discount';
    _manualIsPercent = isManual ? sel.isPercent : false;
    _manualController = TextEditingController(
      text: isManual ? sel.value.toString() : '',
    );
  }

  @override
  void dispose() {
    _manualController.dispose();
    super.dispose();
  }

  void _applyManual() {
    var value = parseFormattedInt(_manualController.text);
    if (_manualIsPercent && value > 100) value = 100;
    if (value <= 0) {
      Navigator.of(context).pop(const _DiscountSelection(null));
      return;
    }
    Navigator.of(context).pop(
      _DiscountSelection(
        DiscountItem(
          id: 'manual-checkout-discount',
          name: _manualIsPercent ? '$value%' : formatRupiah(value),
          isPercent: _manualIsPercent,
          value: value,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: EcoSheetShell(
        padding: const EdgeInsets.fromLTRB(18, 4, 18, 18),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Diskon',
                style: ecoText(
                  size: 17.5,
                  weight: FontWeight.w700,
                  color: const Color(0xFF4D4D4D),
                ),
              ),
              if (widget.discounts.isNotEmpty) ...[
                const SizedBox(height: 10),
                for (final disc in widget.discounts) ...[
                  Material(
                    color: widget.selected?.id == disc.id
                        ? EcoColors.greenPale
                        : const Color(0xFFF7F7F7),
                    borderRadius: BorderRadius.circular(10),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: () =>
                          Navigator.of(context).pop(_DiscountSelection(disc)),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    disc.name,
                                    style: ecoText(
                                      size: 14,
                                      weight: FontWeight.w700,
                                      color: EcoColors.textDark,
                                    ),
                                  ),
                                  if (disc.restrictToProducts)
                                    Text(
                                      'Khusus ${disc.productIds.length} produk terpilih',
                                      style: ecoText(
                                        size: 11.5,
                                        color: EcoColors.textSoft,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                            Text(
                              disc.isPercent
                                  ? '${disc.value}%'
                                  : formatRupiah(disc.value),
                              style: ecoText(
                                size: 13.5,
                                weight: FontWeight.w700,
                                color: EcoColors.greenDeep,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                ],
                const Divider(height: 18),
              ] else
                const SizedBox(height: 10),
              Text(
                'Diskon Manual',
                style: ecoText(
                  size: 13.5,
                  weight: FontWeight.w700,
                  color: const Color(0xFF666666),
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: _OutlinedField(
                      child: TextField(
                        controller: _manualController,
                        keyboardType: TextInputType.number,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                        ],
                        style: ecoText(size: 15, color: EcoColors.textDark),
                        cursorColor: EcoColors.greenDeep,
                        decoration: InputDecoration(
                          isCollapsed: true,
                          border: InputBorder.none,
                          hintText: _manualIsPercent ? '0 - 100' : '0',
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  ChoiceChip(
                    label: const Text('Rp'),
                    selected: !_manualIsPercent,
                    onSelected: (_) => setState(() => _manualIsPercent = false),
                  ),
                  const SizedBox(width: 6),
                  ChoiceChip(
                    label: const Text('%'),
                    selected: _manualIsPercent,
                    onSelected: (_) => setState(() => _manualIsPercent = true),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  if (widget.selected != null) ...[
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => Navigator.of(context)
                            .pop(const _DiscountSelection(null)),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: const Color(0xFFB33F3F),
                          side: const BorderSide(color: Color(0xFFE0B4B4)),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(24),
                          ),
                          padding: const EdgeInsets.symmetric(vertical: 12),
                        ),
                        child: Text(
                          'HAPUS DISKON',
                          style: ecoText(
                            size: 13,
                            weight: FontWeight.w700,
                            color: const Color(0xFFB33F3F),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                  ],
                  Expanded(
                    child: EcoPillButton(
                      label: 'TERAPKAN',
                      height: 44,
                      onTap: _applyManual,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
