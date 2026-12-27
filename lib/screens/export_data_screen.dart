import 'package:flutter/material.dart';

import '../theme.dart';
import '../utils/format.dart';
import '../widgets/common.dart';

/// Ekspor Data screen opened from the download icon on Hari Ini.
class ExportDataScreen extends StatefulWidget {
  const ExportDataScreen({super.key});

  @override
  State<ExportDataScreen> createState() => _ExportDataScreenState();
}

class _ExportDataScreenState extends State<ExportDataScreen> {
  late DateTime _startDate;
  late DateTime _endDate;
  bool _includeDetails = true;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _startDate = DateTime(now.year, now.month, now.day);
    _endDate = DateTime(now.year, now.month, now.day);
  }

  Future<void> _pickDate({required bool isStart}) async {
    final initial = isStart ? _startDate : _endDate;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2020),
      lastDate: DateTime(2035),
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
    if (picked == null || !mounted) return;
    setState(() {
      if (isStart) {
        _startDate = picked;
        if (_endDate.isBefore(_startDate)) _endDate = picked;
      } else {
        _endDate = picked;
        if (_endDate.isBefore(_startDate)) _startDate = picked;
      }
    });
  }

  void _export() {
    final detailsNote = _includeDetails
        ? 'dengan rincian produk'
        : 'tanpa rincian produk';
    showEcoInfoDialog(
      context,
      title: 'Ekspor Data',
      message:
          'Berkas XLSX (${formatTanggal(_startDate)} - ${formatTanggal(_endDate)}) $detailsNote siap diekspor (demo UI).',
    );
  }

  @override
  Widget build(BuildContext context) {
    return EcoScaffold(
      bodyColor: Colors.white,
      bottomColor: Colors.white,
      header: EcoAppBar(
        title: 'Ekspor Data',
        leading: EcoIconButton(
          icon: Icons.arrow_back_rounded,
          tooltip: 'Kembali',
          onTap: () => Navigator.of(context).maybePop(),
        ),
      ),
      bottom: Padding(
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
        child: EcoPillButton(
          label: 'EKSPOR DATA',
          onTap: _export,
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.all(15),
              decoration: BoxDecoration(
                color: EcoColors.greenPale,
                borderRadius: BorderRadius.circular(10),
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
                    child: Text(
                      'Data akan diekspor sebagai dokumen XLSX (Excel). Pengeluaran tidak termasuk dalam dokumen ini.',
                      style: ecoText(
                        size: 13.8,
                        color: const Color(0xFF2E5E2A),
                        height: 1.35,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 22),
            Text(
              'Tanggal Awal',
              style: ecoText(
                size: 15,
                weight: FontWeight.w700,
                color: const Color(0xFF555555),
              ),
            ),
            const SizedBox(height: 10),
            _DatePillButton(
              label: formatHariTanggal(_startDate),
              onTap: () => _pickDate(isStart: true),
            ),
            const SizedBox(height: 20),
            Text(
              'Tanggal Akhir',
              style: ecoText(
                size: 15,
                weight: FontWeight.w700,
                color: const Color(0xFF555555),
              ),
            ),
            const SizedBox(height: 10),
            _DatePillButton(
              label: formatHariTanggal(_endDate),
              onTap: () => _pickDate(isStart: false),
            ),
            const SizedBox(height: 22),
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => setState(() => _includeDetails = !_includeDetails),
              child: Row(
                children: [
                  EcoRoundCheckbox(value: _includeDetails),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'Masukkan rincian produk pada transaksi',
                      style: ecoText(
                        size: 14.5,
                        weight: FontWeight.w600,
                        color: const Color(0xFF5F6B80),
                      ),
                    ),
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

class _DatePillButton extends StatelessWidget {
  const _DatePillButton({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: EcoColors.header,
      shape: const StadiumBorder(),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.calendar_today_rounded,
                size: 19,
                color: EcoColors.greenDeep,
              ),
              const SizedBox(width: 12),
              Text(
                label,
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
    );
  }
}
