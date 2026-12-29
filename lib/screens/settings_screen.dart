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

  Future<String?> _pickOption(
    BuildContext context, {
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

  Future<String?> _pickSortOrder(BuildContext context, String selected) {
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
                  const Icon(
                    Icons.sort_rounded,
                    size: 24,
                    color: Color(0xFF757575),
                  ),
                  const SizedBox(width: 14),
                  Text(
                    'Urutkan',
                    style: ecoText(
                      size: 22,
                      weight: FontWeight.w700,
                      color: const Color(0xFF757575),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              for (final option in _sortOptions)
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
              final picked = await _pickOption(
                context,
                title: 'Mata Uang',
                options: const ['IDR', 'USD', 'SGD'],
                selected: state.currency,
              );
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
              final picked = await _pickOption(
                context,
                title: 'Tema',
                options: const ['Sistem', 'Terang', 'Gelap'],
                selected: state.themeName,
              );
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
