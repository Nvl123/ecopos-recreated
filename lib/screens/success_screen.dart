import 'package:flutter/material.dart';

import '../domain/numbering_generator.dart';
import '../models.dart';
import '../theme.dart';
import '../utils/format.dart';
import '../widgets/common.dart';
import '../widgets/receipt_dialog.dart';

/// Payment success screen shown after Bayar Lunas.
class SuccessScreen extends StatelessWidget {
  const SuccessScreen({super.key, required this.transaction});

  final TransactionRecord transaction;

  void _finish(BuildContext context) {
    Navigator.of(context).popUntil((route) => route.isFirst);
  }

  @override
  Widget build(BuildContext context) {
    return EcoScaffold(
      statusColor: EcoColors.statusGray,
      headerColor: EcoColors.bg,
      bottomColor: EcoColors.bg,
      header: SizedBox(
        height: 55,
        child: Align(
          alignment: Alignment.centerLeft,
          child: Padding(
            padding: const EdgeInsets.only(left: 6),
            child: EcoIconButton(
              icon: Icons.close_rounded,
              size: 26,
              tooltip: 'Tutup',
              onTap: () => _finish(context),
            ),
          ),
        ),
      ),
      bottom: Padding(
        padding: const EdgeInsets.fromLTRB(14, 6, 14, 10),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              height: 44,
              child: EcoPillButton(
                label: 'STRUK',
                height: 44,
                backgroundColor: Colors.transparent,
                foregroundColor: EcoColors.greenDeep,
                borderColor: EcoColors.greenDeep,
                leading: const Icon(
                  Icons.receipt_rounded,
                  size: 22,
                  color: EcoColors.greenDeep,
                ),
                onTap: () => showReceiptDialog(context, transaction),
              ),
            ),
            const SizedBox(height: 12),
            EcoPillButton(
              label: 'SELESAI',
              onTap: () => _finish(context),
            ),
          ],
        ),
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 34),
          Center(
            child: Text(
              'TRANSAKSI',
              style: ecoText(size: 13.5, color: EcoColors.text),
            ),
          ),
          const SizedBox(height: 7),
          Center(
            child: Text(
              transaction.invoice,
              style: ecoText(size: 24, color: EcoColors.text),
            ),
          ),
          if (transaction.queueNumber != null) ...[
            const SizedBox(height: 8),
            Center(
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: EcoColors.greenPale,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Text(
                  'Antrian ${QueueNumberScheduler.formatQueueNumber(transaction.queueNumber!)}',
                  style: ecoText(
                    size: 13.5,
                    weight: FontWeight.w700,
                    color: EcoColors.greenDeep,
                  ),
                ),
              ),
            ),
          ],
          const SizedBox(height: 21),
          Center(
            child: Container(
              width: 74,
              height: 74,
              decoration: BoxDecoration(
                color: transaction.isUnpaid
                    ? const Color(0xFFE28B3C)
                    : EcoColors.successCircle,
                shape: BoxShape.circle,
              ),
              alignment: Alignment.center,
              child: Icon(
                transaction.isUnpaid
                    ? Icons.schedule_rounded
                    : Icons.check_rounded,
                size: 52,
                color: Colors.white,
              ),
            ),
          ),
          const SizedBox(height: 14),
          Center(
            child: Text(
              transaction.status,
              style: ecoText(
                size: 33,
                weight: FontWeight.w400,
                color: EcoColors.text,
                height: 1.1,
              ),
            ),
          ),
          const SizedBox(height: 36),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Column(
              children: [
                _SuccessRow(
                  label: 'Total',
                  value: formatRupiah(transaction.total),
                ),
                const SizedBox(height: 7),
                _SuccessRow(
                  label: 'Pembayaran',
                  value: formatRupiah(transaction.paid),
                ),
                if (transaction.isUnpaid) ...[
                  const SizedBox(height: 7),
                  _SuccessRow(
                    label: 'Sisa',
                    value: formatRupiah(transaction.remaining),
                  ),
                ],
                const SizedBox(height: 8),
                _SuccessRow(
                  label: 'Kembali',
                  value: formatRupiah(transaction.change),
                ),
              ],
            ),
          ),
          const Spacer(),
        ],
      ),
    );
  }
}

class _SuccessRow extends StatelessWidget {
  const _SuccessRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 94,
          child: Text(
            label,
            style: ecoText(
              size: 22,
              weight: FontWeight.w400,
              color: EcoColors.text,
              height: 1.15,
            ),
          ),
        ),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            value,
            textAlign: TextAlign.right,
            style: ecoText(
              size: 24,
              weight: FontWeight.w400,
              color: EcoColors.cyan,
              height: 1.1,
            ),
          ),
        ),
      ],
    );
  }
}
