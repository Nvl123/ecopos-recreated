import 'package:flutter/material.dart';

import '../domain/numbering_generator.dart';
import '../models.dart';
import '../state.dart';
import '../theme.dart';
import '../utils/format.dart';
import 'common.dart';
import 'eco_media_image.dart';

/// Shows a printable-looking receipt preview for [record].
Future<void> showReceiptDialog(BuildContext context, TransactionRecord record) {
  return showDialog<void>(
    context: context,
    builder: (ctx) {
      return Dialog(
        backgroundColor: Colors.white,
        insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 28),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 340),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
                  child: _ReceiptBody(record: record),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 6, 20, 18),
                child: EcoPillButton(
                  label: 'TUTUP',
                  height: 42,
                  onTap: () => Navigator.of(ctx).pop(),
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}

class _ReceiptBody extends StatelessWidget {
  const _ReceiptBody({required this.record});

  final TransactionRecord record;

  @override
  Widget build(BuildContext context) {
    const dark = Color(0xFF3D3D3D);
    final storeLogoKey = EcoScope.of(context).receiptStoreLogoKey;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (storeLogoKey.isNotEmpty) ...[
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                maxWidth: 180,
                maxHeight: 75,
              ),
              child: EcoMediaImage(
                imageKey: storeLogoKey,
                fit: BoxFit.contain,
                fallbackBuilder: (_) => const SizedBox.shrink(),
              ),
            ),
          ),
          const SizedBox(height: 8),
        ],
        Center(
          child: Text(
            'ECO POS',
            style: ecoText(
              size: 22,
              weight: FontWeight.w900,
              color: EcoColors.greenDeep,
              letterSpacing: 0.5,
            ),
          ),
        ),
        const SizedBox(height: 2),
        Center(
          child: Text(
            'Struk Transaksi',
            style: ecoText(size: 12, color: EcoColors.text),
          ),
        ),
        const SizedBox(height: 12),
        const DashedDivider(color: Color(0xFFCFCFCF)),
        const SizedBox(height: 10),
        _kv('No. Invoice', record.invoice),
        if (record.queueNumber != null)
          _kv(
            'No. Antrian',
            QueueNumberScheduler.formatQueueNumber(record.queueNumber!),
          ),
        _kv('Tanggal', formatTanggalWaktu(record.createdAt)),
        _kv('Pembayaran', record.method),
        if (record.customer != 'Tidak ada' && record.customer.isNotEmpty)
          _kv('Pelanggan', record.customer),
        const SizedBox(height: 10),
        const DashedDivider(color: Color(0xFFCFCFCF)),
        const SizedBox(height: 10),
        for (final item in record.items) ...[
          Text(
            item.displayName,
            style: ecoText(size: 13, weight: FontWeight.w700, color: dark),
          ),
          const SizedBox(height: 2),
          Row(
            children: [
              Text(
                '${formatQty(item.qty)} ${item.unitName} x ${formatRupiah(item.unitPrice)}',
                style: ecoText(size: 12, color: EcoColors.text),
              ),
              const Spacer(),
              Text(
                formatRupiah(item.subtotal),
                style: ecoText(size: 12.5, weight: FontWeight.w700, color: dark),
              ),
            ],
          ),
          const SizedBox(height: 8),
        ],
        const DashedDivider(color: Color(0xFFCFCFCF)),
        const SizedBox(height: 10),
        if (record.hasAdjustments) ...[
          _kv('Subtotal', formatRupiah(record.subtotal)),
          if (record.discountAmount > 0)
            _kv('Diskon', '-${formatRupiah(record.discountAmount)}'),
          if (record.shippingFee > 0)
            _kv('Pengiriman', formatRupiah(record.shippingFee)),
          if (record.serviceFee > 0)
            _kv('Layanan', formatRupiah(record.serviceFee)),
          if (record.taxAmount > 0)
            _kv(
              record.taxInclusive ? 'Pajak (Inklusif)' : 'Pajak',
              formatRupiah(record.taxAmount),
            ),
        ],
        _kv('Total Akhir', formatRupiah(record.total), bold: true),
        _kv('Dibayar (${record.method})', formatRupiah(record.paid)),
        if (record.isUnpaid) _kv('Sisa Tagihan', formatRupiah(record.remaining)),
        _kv('Kembali', formatRupiah(record.change)),
        _kv('Status', record.status, bold: true),
        if (record.note.trim().isNotEmpty) ...[
          const SizedBox(height: 8),
          const DashedDivider(color: Color(0xFFCFCFCF)),
          const SizedBox(height: 8),
          Text(
            'Catatan',
            style: ecoText(size: 11.5, color: EcoColors.textSoft),
          ),
          const SizedBox(height: 2),
          Text(
            record.note,
            style: ecoText(size: 13, color: dark, height: 1.3),
          ),
        ],
        const SizedBox(height: 14),
        const DashedDivider(color: Color(0xFFCFCFCF)),
        const SizedBox(height: 10),
        Center(
          child: Text(
            'Terima kasih telah berbelanja',
            style: ecoText(size: 12, color: EcoColors.text),
          ),
        ),
        const SizedBox(height: 2),
        Center(
          child: Text(
            'Dicetak dari demo ECO POS',
            style: ecoText(size: 10.5, color: EcoColors.textFaint),
          ),
        ),
      ],
    );
  }

  Widget _kv(String label, String value, {bool bold = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2.5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: ecoText(size: 12.5, color: EcoColors.text),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: ecoText(
                size: 12.5,
                weight: bold ? FontWeight.w700 : FontWeight.w400,
                color: const Color(0xFF3D3D3D),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
