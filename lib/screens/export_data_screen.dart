import 'package:flutter/material.dart';

import '../data/cloud/cloud_auth_api.dart';
import '../data/export/transaction_export_handler.dart';
import '../domain/transaction_export.dart';
import '../state.dart';
import '../theme.dart';
import '../utils/format.dart';
import '../widgets/common.dart';

/// Ekspor Data screen opened from the download icon on Hari Ini.
class ExportDataScreen extends StatefulWidget {
  const ExportDataScreen({super.key, this.handler});

  /// Optional handler override used by tests; defaults to the device handler.
  final TransactionExportHandler? handler;

  @override
  State<ExportDataScreen> createState() => _ExportDataScreenState();
}

class _ExportDataScreenState extends State<ExportDataScreen> {
  late DateTime _startDate;
  late DateTime _endDate;
  bool _includeDetails = true;
  bool _archiveToCloud = false;
  bool _busy = false;
  late final TransactionExportHandler _handler;
  late final bool _ownsHandler;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _startDate = DateTime(now.year, now.month, now.day);
    _endDate = DateTime(now.year, now.month, now.day);
    _ownsHandler = widget.handler == null;
    _handler = widget.handler ?? DeviceTransactionExportHandler();
  }

  @override
  void dispose() {
    if (_ownsHandler) {
      _handler.dispose();
    }
    super.dispose();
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

  Future<void> _export() async {
    if (_busy) return;
    final state = EcoScope.read(context);
    final file = TransactionExporter.build(
      transactions: state.transactions,
      startDate: _startDate,
      endDate: _endDate,
      includeDetails: _includeDetails,
    );

    if (file.transactionCount == 0) {
      await showEcoInfoDialog(
        context,
        title: 'Ekspor Data',
        message:
            'Tidak ada transaksi pemasukan pada rentang '
            '${formatTanggalRange(_startDate, _endDate)}.',
      );
      return;
    }

    final token = state.auth.session?.token;
    final shouldArchive = _archiveToCloud && token != null && token.isNotEmpty;
    final renderObject = context.findRenderObject();
    final shareOrigin = renderObject is RenderBox && renderObject.hasSize
        ? renderObject.localToGlobal(Offset.zero) & renderObject.size
        : null;

    setState(() => _busy = true);
    try {
      final outcome = await _handler.deliver(
        file: file,
        archiveToCloud: shouldArchive,
        token: token,
        sharePositionOrigin: shareOrigin,
      );
      if (!mounted) return;

      final detailNote = _includeDetails
          ? 'dengan ${file.itemCount} rincian produk'
          : 'tanpa rincian produk';
      final message = StringBuffer(
        '${file.transactionCount} transaksi $detailNote berhasil diekspor '
        'ke ${file.fileName} '
        '(${formatTanggalRange(_startDate, _endDate)}).',
      );
      if (outcome.archived) {
        message.write(
          '\n\nArsip Cloud tersimpan dengan kunci ${outcome.archiveKey}.',
        );
      } else if (outcome.archiveError != null) {
        message.write('\n\nArsip Cloud gagal: ${outcome.archiveError}.');
      }
      await showEcoInfoDialog(
        context,
        title: 'Ekspor Selesai',
        message: message.toString(),
      );
    } catch (error) {
      if (!mounted) return;
      final detail = error is CloudApiException
          ? error.message
          : 'Gagal mengekspor data. Coba lagi.';
      await showEcoInfoDialog(context, title: 'Ekspor Gagal', message: detail);
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = EcoScope.of(context);
    final signedIn = state.auth.isSignedIn;
    final matching = TransactionExporter.filterTransactions(
      transactions: state.transactions,
      startDate: _startDate,
      endDate: _endDate,
    );
    final matchingTotal = matching.fold<int>(0, (sum, trx) => sum + trx.total);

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
          key: const ValueKey('export-submit-button'),
          label: _busy ? 'MENGEKSPOR...' : 'EKSPOR DATA',
          onTap: _busy ? null : _export,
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
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Data akan diekspor sebagai dokumen XLSX (Excel). Pengeluaran tidak termasuk dalam dokumen ini.',
                          style: ecoText(
                            size: 13.8,
                            color: const Color(0xFF2E5E2A),
                            height: 1.35,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          '${matching.length} transaksi · ${formatRupiah(matchingTotal)}',
                          style: ecoText(
                            size: 13.2,
                            weight: FontWeight.w700,
                            color: const Color(0xFF2E5E2A),
                          ),
                        ),
                      ],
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
            const SizedBox(height: 18),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: EcoColors.greenPale,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.cloud_upload_rounded,
                    size: 26,
                    color: Color(0xFF2E5E2A),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Arsipkan ke Cloud (R2)',
                          style: ecoText(
                            size: 14.5,
                            weight: FontWeight.w700,
                            color: const Color(0xFF2E5E2A),
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          signedIn
                              ? 'Salinan berkas .xlsx disimpan di penyimpanan Cloud toko.'
                              : 'Masuk ke akun toko (Menu > Akun & Perangkat) untuk mengarsipkan ke Cloud.',
                          style: ecoText(
                            size: 12.5,
                            color: const Color(0xFF2E5E2A),
                            height: 1.3,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (signedIn) ...[
                    const SizedBox(width: 10),
                    EcoSwitch(
                      key: const ValueKey('export-archive-switch'),
                      value: _archiveToCloud,
                      onChanged: _busy
                          ? (_) {}
                          : (value) => setState(() => _archiveToCloud = value),
                    ),
                  ],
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
