import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../state.dart';
import '../theme.dart';
import '../utils/format.dart';
import '../widgets/common.dart';

/// Perhitungan Biaya screen: PENGIRIMAN, LAYANAN, and PAJAK sections.
class FeeCalculationScreen extends StatelessWidget {
  const FeeCalculationScreen({super.key});

  Future<int?> _editNumber(
    BuildContext context, {
    required String title,
    required int initialValue,
    String? prefixText,
    String? suffixText,
  }) async {
    final controller = TextEditingController(text: initialValue.toString());
    final result = await showDialog<int>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: controller,
          autofocus: true,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          style: ecoText(size: 15, color: EcoColors.textDark),
          cursorColor: EcoColors.greenDeep,
          decoration: InputDecoration(
            prefixText: prefixText,
            suffixText: suffixText,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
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
              final value = int.tryParse(controller.text.trim()) ?? 0;
              Navigator.of(ctx).pop(value);
            },
            child: Text(
              'Simpan',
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
    controller.dispose();
    return result;
  }

  Future<String?> _editText(
    BuildContext context, {
    required String title,
    required String initialValue,
  }) async {
    final controller = TextEditingController(text: initialValue);
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: controller,
          autofocus: true,
          style: ecoText(size: 15, color: EcoColors.textDark),
          cursorColor: EcoColors.greenDeep,
          decoration: InputDecoration(
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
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
              final text = controller.text.trim();
              if (text.isEmpty) return;
              Navigator.of(ctx).pop(text);
            },
            child: Text(
              'Simpan',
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
    controller.dispose();
    return result;
  }

  @override
  Widget build(BuildContext context) {
    final state = EcoScope.of(context);

    return EcoScaffold(
      bodyColor: Colors.white,
      header: EcoAppBar(
        title: 'Perhitungan Biaya',
        leading: EcoIconButton(
          icon: Icons.arrow_back_rounded,
          tooltip: 'Kembali',
          onTap: () => Navigator.of(context).maybePop(),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 30),
        children: [
          const _FeeSectionLabel('PENGIRIMAN', first: true),
          _FeeValueRow(
            icon: Icons.local_shipping_rounded,
            label: 'Biaya Pengiriman',
            value: 'Rp${formatNumber(state.shippingFee)},00',
            onTap: () async {
              final val = await _editNumber(
                context,
                title: 'Biaya Pengiriman',
                initialValue: state.shippingFee,
                prefixText: 'Rp ',
              );
              if (val != null) {
                state.setSetting(() => state.shippingFee = val);
              }
            },
          ),
          _FeeSwitchRow(
            label: 'Sertakan Biaya Pengiriman dalam pajak',
            value: state.includeShippingInTax,
            onChanged: (v) =>
                state.setSetting(() => state.includeShippingInTax = v),
          ),
          const _FeeSectionLabel('LAYANAN'),
          _FeeValueRow(
            icon: Icons.volunteer_activism_rounded,
            label: 'Biaya Layanan',
            value: '${state.serviceFeePercent}%',
            onTap: () async {
              final val = await _editNumber(
                context,
                title: 'Biaya Layanan',
                initialValue: state.serviceFeePercent,
                suffixText: '%',
              );
              if (val != null) {
                state.setSetting(
                  () => state.serviceFeePercent = val.clamp(0, 100),
                );
              }
            },
          ),
          _FeeSwitchRow(
            label: 'Sertakan Biaya Layanan dalam pajak',
            value: state.includeServiceInTax,
            onChanged: (v) =>
                state.setSetting(() => state.includeServiceInTax = v),
          ),
          const _FeeSectionLabel('PAJAK'),
          _FeeValueRow(
            icon: Icons.account_balance_rounded,
            label: 'Pajak',
            value: '${state.taxPercent}%',
            onTap: () async {
              final val = await _editNumber(
                context,
                title: 'Pajak',
                initialValue: state.taxPercent,
                suffixText: '%',
              );
              if (val != null) {
                state.setSetting(() => state.taxPercent = val.clamp(0, 100));
              }
            },
          ),
          _FeeValueRow(
            icon: Icons.edit_rounded,
            label: 'Nama',
            value: state.taxName,
            onTap: () async {
              final val = await _editText(
                context,
                title: 'Nama Pajak',
                initialValue: state.taxName,
              );
              if (val != null) {
                state.setSetting(() => state.taxName = val);
              }
            },
          ),
          _FeeSwitchRow(
            label: 'Hitung pajak sebagai pendapatan',
            value: state.countTaxAsIncome,
            onChanged: (v) =>
                state.setSetting(() => state.countTaxAsIncome = v),
          ),
          _FeeSwitchRow(
            label: 'Inklusif',
            subtitle: 'Hanya berlaku untuk transaksi baru',
            value: state.taxInclusive,
            onChanged: (v) => state.setSetting(() => state.taxInclusive = v),
          ),
        ],
      ),
    );
  }
}

class _FeeSectionLabel extends StatelessWidget {
  const _FeeSectionLabel(this.label, {this.first = false});

  final String label;
  final bool first;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(16, first ? 16 : 22, 16, 10),
      child: Text(
        label,
        style: ecoText(
          size: 20,
          weight: FontWeight.w700,
          color: const Color(0xFF757575),
        ),
      ),
    );
  }
}

class _FeeValueRow extends StatelessWidget {
  const _FeeValueRow({
    required this.icon,
    required this.label,
    required this.value,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final String value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 54),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Row(
              children: [
                SizedBox(
                  width: 28,
                  child: Center(
                    child: Icon(
                      icon,
                      size: 25,
                      color: const Color(0xFF8A8A8A),
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Text(
                    label,
                    style: ecoText(
                      size: 15,
                      weight: FontWeight.w700,
                      color: const Color(0xFF6B6B6B),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  value,
                  style: ecoText(
                    size: 14.5,
                    color: const Color(0xFF6B6B6B),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _FeeSwitchRow extends StatelessWidget {
  const _FeeSwitchRow({
    required this.label,
    this.subtitle,
    required this.value,
    required this.onChanged,
  });

  final String label;
  final String? subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: () => onChanged(!value),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 54),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      label,
                      style: ecoText(
                        size: 15,
                        weight: FontWeight.w700,
                        color: const Color(0xFF6B6B6B),
                        height: 1.25,
                      ),
                    ),
                    if (subtitle != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        subtitle!,
                        style: ecoText(
                          size: 12.5,
                          color: const Color(0xFF7A7A7A),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 12),
              EcoSwitch(value: value, onChanged: onChanged),
            ],
          ),
        ),
      ),
    );
  }
}
