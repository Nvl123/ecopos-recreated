import 'package:flutter/material.dart';

import '../theme.dart';
import '../utils/format.dart';
import '../widgets/common.dart';

enum DateFilterPreset {
  hariIni,
  bulanIni,
  kemarin,
  bulanLalu,
  mingguIni,
  tahunIni,
  mingguLalu,
  tahunLalu,
}

String _presetLabel(DateFilterPreset preset) {
  switch (preset) {
    case DateFilterPreset.hariIni:
      return 'Hari Ini';
    case DateFilterPreset.bulanIni:
      return 'Bulan Ini';
    case DateFilterPreset.kemarin:
      return 'Kemarin';
    case DateFilterPreset.bulanLalu:
      return 'Bulan Lalu';
    case DateFilterPreset.mingguIni:
      return 'Minggu Ini';
    case DateFilterPreset.tahunIni:
      return 'Tahun Ini';
    case DateFilterPreset.mingguLalu:
      return 'Minggu Lalu';
    case DateFilterPreset.tahunLalu:
      return 'Tahun Lalu';
  }
}

class TransactionFilter {
  const TransactionFilter({
    this.preset = DateFilterPreset.hariIni,
    this.customRange,
    this.showBatal = true,
    this.showLunas = true,
    this.showBelumLunas = true,
    this.showTransaksi = true,
    this.showPengeluaran = true,
    this.userCustomized = false,
  });

  final DateFilterPreset preset;
  final DateTimeRange? customRange;
  final bool showBatal;
  final bool showLunas;
  final bool showBelumLunas;
  final bool showTransaksi;
  final bool showPengeluaran;
  final bool userCustomized;

  String get headerTitle {
    if (customRange != null) {
      return formatTanggalRange(customRange!.start, customRange!.end);
    }
    return _presetLabel(preset);
  }

  String get headerSubtitle {
    if (showTransaksi && showPengeluaran) return 'Transaksi & Pengeluaran';
    if (showTransaksi) return 'Transaksi';
    if (showPengeluaran) return 'Pengeluaran';
    return 'Tidak ada tipe dipilih';
  }

  (DateTime start, DateTime end) dateRange(DateTime now) {
    if (customRange != null) {
      final s = customRange!.start;
      final e = customRange!.end;
      return (DateTime(s.year, s.month, s.day), DateTime(e.year, e.month, e.day));
    }
    final today = DateTime(now.year, now.month, now.day);
    switch (preset) {
      case DateFilterPreset.hariIni:
        return (today, today);
      case DateFilterPreset.kemarin:
        final y = today.subtract(const Duration(days: 1));
        return (y, y);
      case DateFilterPreset.mingguIni:
        final s = startOfWeek(today);
        return (s, s.add(const Duration(days: 6)));
      case DateFilterPreset.mingguLalu:
        final thisWeek = startOfWeek(today);
        final s = thisWeek.subtract(const Duration(days: 7));
        final e = thisWeek.subtract(const Duration(days: 1));
        return (s, e);
      case DateFilterPreset.bulanIni:
        return (
          DateTime(now.year, now.month, 1),
          DateTime(now.year, now.month + 1, 0),
        );
      case DateFilterPreset.bulanLalu:
        return (
          DateTime(now.year, now.month - 1, 1),
          DateTime(now.year, now.month, 0),
        );
      case DateFilterPreset.tahunIni:
        return (DateTime(now.year, 1, 1), DateTime(now.year, 12, 31));
      case DateFilterPreset.tahunLalu:
        return (DateTime(now.year - 1, 1, 1), DateTime(now.year - 1, 12, 31));
    }
  }
}

/// Saring screen opened from the filter icon on Hari Ini.
class TransactionFilterScreen extends StatefulWidget {
  const TransactionFilterScreen({super.key, required this.initialFilter});

  final TransactionFilter initialFilter;

  @override
  State<TransactionFilterScreen> createState() =>
      _TransactionFilterScreenState();
}

class _TransactionFilterScreenState extends State<TransactionFilterScreen> {
  late DateFilterPreset _preset;
  DateTimeRange? _customRange;
  late bool _showBatal;
  late bool _showLunas;
  late bool _showBelumLunas;
  late bool _showTransaksi;
  late bool _showPengeluaran;

  static const List<(DateFilterPreset, DateFilterPreset)> _gridRows = [
    (DateFilterPreset.hariIni, DateFilterPreset.bulanIni),
    (DateFilterPreset.kemarin, DateFilterPreset.bulanLalu),
    (DateFilterPreset.mingguIni, DateFilterPreset.tahunIni),
    (DateFilterPreset.mingguLalu, DateFilterPreset.tahunLalu),
  ];

  @override
  void initState() {
    super.initState();
    final f = widget.initialFilter;
    _preset = f.preset;
    _customRange = f.customRange;
    _showBatal = f.showBatal;
    _showLunas = f.showLunas;
    _showBelumLunas = f.showBelumLunas;
    _showTransaksi = f.showTransaksi;
    _showPengeluaran = f.showPengeluaran;
  }

  void _reset() {
    setState(() {
      _preset = DateFilterPreset.hariIni;
      _customRange = null;
      _showBatal = true;
      _showLunas = true;
      _showBelumLunas = true;
      _showTransaksi = true;
      _showPengeluaran = true;
    });
  }

  Future<void> _pickCustomRange() async {
    final now = DateTime.now();
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: DateTime(2035),
      initialDateRange: _customRange ??
          DateTimeRange(
            start: DateTime(now.year, now.month, now.day),
            end: DateTime(now.year, now.month, now.day),
          ),
      builder: (context, child) => Theme(
        data: Theme.of(context).copyWith(
          colorScheme: const ColorScheme.light(
            primary: EcoColors.greenDeep,
            onPrimary: Colors.white,
            surface: Colors.white,
          ),
        ),
        child: child!,
      ),
    );
    if (picked != null && mounted) {
      setState(() => _customRange = picked);
    }
  }

  void _apply() {
    Navigator.of(context).pop(
      TransactionFilter(
        preset: _preset,
        customRange: _customRange,
        showBatal: _showBatal,
        showLunas: _showLunas,
        showBelumLunas: _showBelumLunas,
        showTransaksi: _showTransaksi,
        showPengeluaran: _showPengeluaran,
        userCustomized: true,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    const borderColor = Color(0xFFE6E6E6);
    return EcoScaffold(
      bodyColor: Colors.white,
      bottomColor: Colors.white,
      header: EcoAppBar(
        title: 'Saring',
        leading: EcoIconButton(
          icon: Icons.arrow_back_rounded,
          tooltip: 'Kembali',
          onTap: () => Navigator.of(context).maybePop(),
        ),
        actions: [
          EcoIconButton(
            icon: Icons.refresh_rounded,
            tooltip: 'Reset filter',
            onTap: _reset,
          ),
        ],
      ),
      bottom: Padding(
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
        child: EcoPillButton(
          label: 'TERAPKAN',
          onTap: _apply,
        ),
      ),
      body: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (left, right) in _gridRows)
              Container(
                decoration: const BoxDecoration(
                  border: Border(
                    bottom: BorderSide(color: borderColor, width: 1),
                  ),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: _PresetCell(
                        label: _presetLabel(left),
                        selected: _customRange == null && _preset == left,
                        showRightBorder: true,
                        onTap: () => setState(() {
                          _preset = left;
                          _customRange = null;
                        }),
                      ),
                    ),
                    Expanded(
                      child: _PresetCell(
                        label: _presetLabel(right),
                        selected: _customRange == null && _preset == right,
                        showRightBorder: false,
                        onTap: () => setState(() {
                          _preset = right;
                          _customRange = null;
                        }),
                      ),
                    ),
                  ],
                ),
              ),
            Material(
              color: Colors.white,
              child: InkWell(
                onTap: _pickCustomRange,
                child: Container(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
                  decoration: const BoxDecoration(
                    border: Border(
                      bottom: BorderSide(color: borderColor, width: 1),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Atur Rentang',
                        style: ecoText(
                          size: 15.5,
                          weight: FontWeight.w700,
                          color: const Color(0xFF555555),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        _customRange == null
                            ? 'Tidak ada'
                            : formatTanggalRange(
                                _customRange!.start,
                                _customRange!.end,
                              ),
                        style: ecoText(
                          size: 13.5,
                          color: const Color(0xFF757575),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 18, 16, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Pembayaran',
                    style: ecoText(
                      size: 15.5,
                      weight: FontWeight.w700,
                      color: const Color(0xFF555555),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: [
                      _FilterToggleChip(
                        label: 'Batal',
                        selected: _showBatal,
                        onTap: () => setState(() => _showBatal = !_showBatal),
                      ),
                      _FilterToggleChip(
                        label: 'Lunas',
                        selected: _showLunas,
                        onTap: () => setState(() => _showLunas = !_showLunas),
                      ),
                      _FilterToggleChip(
                        label: 'Belum Lunas',
                        selected: _showBelumLunas,
                        onTap: () =>
                            setState(() => _showBelumLunas = !_showBelumLunas),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 20, 16, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Tipe',
                    style: ecoText(
                      size: 15.5,
                      weight: FontWeight.w700,
                      color: const Color(0xFF555555),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: [
                      _FilterToggleChip(
                        label: 'Transaksi',
                        selected: _showTransaksi,
                        onTap: () =>
                            setState(() => _showTransaksi = !_showTransaksi),
                      ),
                      _FilterToggleChip(
                        label: 'Pengeluaran',
                        selected: _showPengeluaran,
                        onTap: () => setState(
                          () => _showPengeluaran = !_showPengeluaran,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PresetCell extends StatelessWidget {
  const _PresetCell({
    required this.label,
    required this.selected,
    required this.showRightBorder,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final bool showRightBorder;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? EcoColors.blue : Colors.white,
      child: InkWell(
        onTap: onTap,
        child: Container(
          height: 54,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          decoration: showRightBorder
              ? const BoxDecoration(
                  border: Border(
                    right: BorderSide(color: Color(0xFFE6E6E6), width: 1),
                  ),
                )
              : null,
          child: Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: ecoText(
                    size: 15,
                    weight: FontWeight.w700,
                    color: selected
                        ? EcoColors.blueDark
                        : const Color(0xFF666666),
                  ),
                ),
              ),
              if (selected)
                const Icon(
                  Icons.check_rounded,
                  size: 20,
                  color: EcoColors.blueDark,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FilterToggleChip extends StatelessWidget {
  const _FilterToggleChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? EcoColors.blue : Colors.white,
      shape: StadiumBorder(
        side: BorderSide(
          color: selected ? EcoColors.blue : const Color(0xFFD0D0D0),
          width: 1,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (selected) ...[
                const Icon(
                  Icons.check_rounded,
                  size: 17,
                  color: EcoColors.blueDark,
                ),
                const SizedBox(width: 6),
              ],
              Text(
                label,
                style: ecoText(
                  size: 14.5,
                  weight: selected ? FontWeight.w600 : FontWeight.w500,
                  color: selected
                      ? EcoColors.blueDark
                      : const Color(0xFF666666),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
