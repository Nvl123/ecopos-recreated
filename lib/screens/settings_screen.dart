import 'package:flutter/material.dart';

import '../state.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'fee_calculation_screen.dart';
import 'invoice_number_screen.dart';
import 'queue_number_screen.dart';
import 'receipt_settings_screen.dart';

/// Pengaturan screen with sectioned settings rows and working sub-screens.
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  static const List<String> _sortOptions = [
    'Produk baru di atas',
    'Produk baru di bawah',
    'Nama A-Z',
    'Nama Z-A',
    'Harga terkecil',
    'Harga termahal',
  ];

  static const List<({String code, String name, String symbol})> _currencies = [
    (code: 'USD', name: 'United States Dollar', symbol: r'$'),
    (code: 'EUR', name: 'Euro', symbol: '€'),
    (code: 'JPY', name: 'Japanese Yen', symbol: '¥'),
    (code: 'GBP', name: 'British Pound', symbol: '£'),
    (code: 'CNY', name: 'China Yuan Renminbi', symbol: '¥'),
    (code: 'KRW', name: 'South Korea Won', symbol: '₩'),
    (code: 'INR', name: 'Indian Rupee', symbol: '₹'),
    (code: 'BRL', name: 'Brazil Real', symbol: r'R$'),
    (code: 'IDR', name: 'Indonesia Rupiah', symbol: 'Rp'),
    (code: 'PHP', name: 'Philippines Peso', symbol: '₱'),
    (code: 'AFN', name: 'Afghanistan Afghani', symbol: '؋'),
    (code: 'ALL', name: 'Albanian Lek', symbol: 'L'),
    (code: 'SGD', name: 'Singapore Dollar', symbol: r'S$'),
    (code: 'MYR', name: 'Malaysian Ringgit', symbol: 'RM'),
    (code: 'THB', name: 'Thai Baht', symbol: '฿'),
  ];

  static const List<String> _themeOptions = ['Sistem', 'Terang', 'Gelap'];

  Future<String?> _pickCurrency(BuildContext context, String selected) {
    return showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => _CurrencyPickerSheet(
        currencies: _currencies,
        selected: selected,
      ),
    );
  }

  Future<String?> _pickTheme(BuildContext context, String selected) {
    return _showCheckDialog(
      context,
      title: 'Tema',
      icon: Icons.format_paint_rounded,
      options: _themeOptions,
      selected: selected,
    );
  }

  Future<String?> _pickSortOrder(BuildContext context, String selected) {
    return _showCheckDialog(
      context,
      title: 'Urutkan',
      icon: Icons.sort_rounded,
      options: _sortOptions,
      selected: selected,
    );
  }

  Future<String?> _showCheckDialog(
    BuildContext context, {
    required String title,
    required IconData icon,
    required List<String> options,
    required String selected,
  }) {
    return showDialog<String>(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        insetPadding: const EdgeInsets.symmetric(horizontal: 28, vertical: 24),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(22, 22, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(icon, size: 24, color: const Color(0xFF757575)),
                  const SizedBox(width: 14),
                  Text(
                    title,
                    style: ecoText(
                      size: 22,
                      weight: FontWeight.w700,
                      color: const Color(0xFF757575),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              for (final option in options)
                InkWell(
                  borderRadius: BorderRadius.circular(6),
                  onTap: () => Navigator.of(ctx).pop(option),
                  child: SizedBox(
                    height: 44,
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            option,
                            style: ecoText(
                              size: 15.5,
                              color: const Color(0xFF555555),
                            ),
                          ),
                        ),
                        if (option == selected)
                          const Icon(
                            Icons.check_rounded,
                            size: 20,
                            color: Color(0xFF757575),
                          ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = EcoScope.of(context);

    return EcoScaffold(
      header: EcoAppBar(
        title: 'Pengaturan',
        leading: EcoIconButton(
          icon: Icons.arrow_back_rounded,
          tooltip: 'Kembali',
          onTap: () => Navigator.of(context).maybePop(),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 30),
        children: [
          const _SectionLabel('UMUM', first: true),
          _SettingsRow(
            icon: Icons.attach_money_rounded,
            label: 'Mata Uang',
            trailing: _ValueText(state.currency),
            onTap: () async {
              final picked = await _pickCurrency(context, state.currency);
              if (picked != null) {
                state.setSetting(() => state.currency = picked);
                if (picked != 'IDR' && context.mounted) {
                  showEcoSnack(
                    context,
                    'Demo UI ini tetap menampilkan nominal dalam Rupiah',
                  );
                }
              }
            },
          ),
          _SettingsRow(
            iconWidget: Text(
              '0',
              style: ecoText(
                size: 22,
                weight: FontWeight.w700,
                color: const Color(0xFF909090),
              ),
            ),
            label: 'Pakai angka desimal',
            trailing: EcoSwitch(
              value: state.useDecimal,
              onChanged: (value) =>
                  state.setSetting(() => state.useDecimal = value),
            ),
          ),
          _SettingsRow(
            icon: Icons.format_paint_rounded,
            label: 'Tema',
            trailing: _ValueText(state.themeName),
            onTap: () async {
              final picked = await _pickTheme(context, state.themeName);
              if (picked != null) {
                state.setSetting(() => state.themeName = picked);
              }
            },
          ),
          const _SectionLabel('KERANJANG'),
          _SettingsRow(
            icon: Icons.sort_rounded,
            label: 'Urutkan',
            trailing: _ValueText(state.sortOrder),
            onTap: () async {
              final picked = await _pickSortOrder(context, state.sortOrder);
              if (picked != null) {
                state.setSetting(() => state.sortOrder = picked);
              }
            },
          ),
          _SettingsRow(
            icon: Icons.qr_code_scanner_rounded,
            label: 'Suara saat memindai',
            trailing: EcoSwitch(
              value: state.scanSound,
              onChanged: (value) =>
                  state.setSetting(() => state.scanSound = value),
            ),
          ),
          const _SectionLabel('TRANSAKSI'),
          _SettingsRow(
            icon: Icons.receipt_rounded,
            label: 'Struk',
            trailing: const _Chevron(),
            onTap: () {
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const ReceiptSettingsScreen(),
                ),
              );
            },
          ),
          _SettingsRow(
            icon: Icons.calculate_rounded,
            label: 'Perhitungan Biaya',
            trailing: const _Chevron(),
            onTap: () {
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const FeeCalculationScreen(),
                ),
              );
            },
          ),
          _SettingsRow(
            icon: Icons.confirmation_number_rounded,
            label: 'Nomor Antrian',
            trailing: _ValueText(state.queueEnabled ? 'AKTIF' : 'MATI'),
            onTap: () {
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const QueueNumberScreen(),
                ),
              );
            },
          ),
          _SettingsRow(
            icon: Icons.numbers_rounded,
            label: 'Nomor Invoice',
            trailing: const _Chevron(),
            onTap: () {
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const InvoiceNumberScreen(),
                ),
              );
            },
          ),
          _SettingsRow(
            icon: Icons.visibility_off_rounded,
            label: 'Sembunyikan transaksi yang batal',
            trailing: EcoSwitch(
              value: state.hideCancelled,
              onChanged: (value) =>
                  state.setSetting(() => state.hideCancelled = value),
            ),
          ),
          _SettingsRow(
            icon: Icons.unarchive_rounded,
            label: 'Pembatalan transaksi mengisi kembali stok',
            trailing: EcoSwitch(
              value: state.cancelFillsNote,
              onChanged: (value) =>
                  state.setSetting(() => state.cancelFillsNote = value),
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.label, {this.first = false});

  final String label;
  final bool first;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(15, first ? 14 : 17, 15, 8),
      child: Text(
        label,
        style: ecoText(
          size: 20,
          weight: FontWeight.w700,
          color: const Color(0xFF757575),
          height: 1.1,
        ),
      ),
    );
  }
}

class _SettingsRow extends StatelessWidget {
  const _SettingsRow({
    this.icon,
    this.iconWidget,
    required this.label,
    required this.trailing,
    this.onTap,
  });

  final IconData? icon;
  final Widget? iconWidget;
  final String label;
  final Widget trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final row = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 48),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 4),
        child: Row(
          children: [
            SizedBox(
              width: 26,
              child: Center(
                child: iconWidget ??
                    Icon(icon, size: 26, color: const Color(0xFF8E8E8E)),
              ),
            ),
            const SizedBox(width: 13),
            Expanded(
              child: Text(
                label,
                style: ecoText(
                  size: 14.5,
                  weight: FontWeight.w700,
                  color: const Color(0xFF757575),
                  height: 1.28,
                ),
              ),
            ),
            const SizedBox(width: 8),
            trailing,
          ],
        ),
      ),
    );
    if (onTap == null) return row;
    return Material(
      color: Colors.transparent,
      child: InkWell(onTap: onTap, child: row),
    );
  }
}

class _ValueText extends StatelessWidget {
  const _ValueText(this.value);

  final String value;

  @override
  Widget build(BuildContext context) {
    return Text(
      value,
      style: ecoText(size: 12.5, color: const Color(0xFF757575)),
    );
  }
}

class _Chevron extends StatelessWidget {
  const _Chevron();

  @override
  Widget build(BuildContext context) {
    return const Icon(
      Icons.chevron_right_rounded,
      size: 25,
      color: Color(0xFF666666),
    );
  }
}

class _CurrencyPickerSheet extends StatefulWidget {
  const _CurrencyPickerSheet({
    required this.currencies,
    required this.selected,
  });

  final List<({String code, String name, String symbol})> currencies;
  final String selected;

  @override
  State<_CurrencyPickerSheet> createState() => _CurrencyPickerSheetState();
}

class _CurrencyPickerSheetState extends State<_CurrencyPickerSheet> {
  final TextEditingController _searchCtrl = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final q = _query.trim().toLowerCase();
    final filtered = widget.currencies.where((c) {
      if (q.isEmpty) return true;
      return c.code.toLowerCase().contains(q) ||
          c.name.toLowerCase().contains(q) ||
          c.symbol.toLowerCase().contains(q);
    }).toList();

    return Material(
      color: Colors.white,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      clipBehavior: Clip.antiAlias,
      child: SizedBox(
        height: MediaQuery.of(context).size.height * 0.88,
        child: SafeArea(
          top: false,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 18, 16, 10),
                child: EcoOutlinedField(
                  height: 48,
                  child: Row(
                    children: [
                      const Icon(
                        Icons.search_rounded,
                        size: 24,
                        color: Color(0xFF8A8A8A),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextField(
                          controller: _searchCtrl,
                          onChanged: (v) => setState(() => _query = v),
                          style: ecoText(
                            size: 15.5,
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
              ),
              Expanded(
                child: ListView.builder(
                  padding: const EdgeInsets.only(bottom: 16),
                  itemCount: filtered.length,
                  itemBuilder: (context, index) {
                    final item = filtered[index];
                    final active = item.code == widget.selected;
                    return InkWell(
                      onTap: () => Navigator.of(context).pop(item.code),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 20,
                          vertical: 12,
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    item.code,
                                    style: ecoText(
                                      size: 16,
                                      weight: active
                                          ? FontWeight.w700
                                          : FontWeight.w500,
                                      color: active
                                          ? EcoColors.greenDeep
                                          : const Color(0xFF666666),
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    item.name,
                                    style: ecoText(
                                      size: 13.5,
                                      color: const Color(0xFF757575),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Text(
                              item.symbol,
                              style: ecoText(
                                size: 16,
                                color: active
                                    ? EcoColors.greenDeep
                                    : const Color(0xFF666666),
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
