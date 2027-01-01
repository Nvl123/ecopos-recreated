import 'package:flutter/material.dart';

import '../models.dart';
import '../state.dart';
import '../theme.dart';
import '../utils/format.dart';
import '../widgets/common.dart';
import '../widgets/receipt_dialog.dart';
import 'add_transaction_screen.dart';

/// Detail transaksi with Info, Produk and Riwayat tabs.
class TransactionDetailScreen extends StatefulWidget {
  const TransactionDetailScreen({super.key, required this.transactionId});

  final String transactionId;

  @override
  State<TransactionDetailScreen> createState() =>
      _TransactionDetailScreenState();
}

class _TransactionDetailScreenState extends State<TransactionDetailScreen> {
  int _tab = 0;

  Future<void> _cancelTransaction(TransactionRecord trx) async {
    if (trx.isCancelled) {
      showEcoSnack(context, 'Transaksi ini sudah dibatalkan');
      return;
    }
    final ok = await showEcoConfirmDialog(
      context,
      title: 'Batalkan Transaksi',
      message:
          'Transaksi ${trx.invoice} akan dibatalkan. Stok dan laporan akan disesuaikan.',
      confirmLabel: 'Ya, Batalkan',
      confirmColor: const Color(0xFFD9534F),
    );
    if (ok != true || !mounted) return;
    final state = EcoScope.read(context);
    state.cancelTransaction(trx.id);
    if (state.cancelFillsNote && trx.note.trim().isEmpty) {
      state.updateTransactionNote(trx.id, 'Dibatalkan');
    }
    showEcoSnack(context, 'Transaksi dibatalkan');
  }

  void _reorder(TransactionRecord trx) {
    final state = EcoScope.read(context);
    state.fillCartFromItems(trx.items);
    showEcoSnack(context, 'Produk dimasukkan ke keranjang');
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const AddTransactionScreen()),
    );
  }

  Future<void> _editNote(TransactionRecord trx) async {
    final controller = TextEditingController(text: trx.note);
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Catatan Transaksi'),
        content: TextField(
          controller: controller,
          autofocus: true,
          maxLines: 3,
          minLines: 2,
          style: ecoText(size: 14.5, color: EcoColors.textDark),
          cursorColor: EcoColors.greenDeep,
          decoration: InputDecoration(
            hintText: 'Tulis catatan untuk transaksi ini',
            hintStyle: ecoText(size: 14, color: const Color(0xFFADADAD)),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: EcoColors.border),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: EcoColors.green, width: 1.5),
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
            onPressed: () => Navigator.of(ctx).pop(controller.text.trim()),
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
    if (result != null && mounted) {
      EcoScope.read(context).updateTransactionNote(trx.id, result);
      showEcoSnack(context, 'Catatan transaksi diperbarui');
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = EcoScope.of(context);
    final trx = state.transactionById(widget.transactionId);

    return EcoScaffold(
      header: ColoredBox(
        color: EcoColors.header,
        child: Column(
          children: [
            SizedBox(
              height: 55,
              child: Row(
                children: [
                  const SizedBox(width: 8),
                  EcoIconButton(
                    icon: Icons.arrow_back_rounded,
                    tooltip: 'Kembali',
                    onTap: () => Navigator.of(context).maybePop(),
                  ),
                  const SizedBox(width: 18),
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Transaksi',
                          style: ecoText(
                            size: 20,
                            weight: FontWeight.w700,
                            color: EcoColors.greenDeep,
                          ),
                        ),
                        if (trx != null)
                          Text(
                            trx.invoice,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: ecoText(
                              size: 12.5,
                              color: EcoColors.greenDeep.withValues(
                                alpha: 0.92,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 14),
                ],
              ),
            ),
            EcoTabBar(
              selected: _tab,
              onChanged: (index) => setState(() => _tab = index),
              padding: const EdgeInsets.fromLTRB(14, 0, 12, 0),
              items: const [
                EcoTabItem(label: 'INFO', icon: Icons.info_rounded),
                EcoTabItem(label: 'PRODUK', icon: Icons.inventory_2_rounded),
                EcoTabItem(label: 'RIWAYAT', icon: Icons.history_rounded),
              ],
            ),
          ],
        ),
      ),
      body: trx == null
          ? const EcoEmptyPlaceholder(
              icon: Icons.receipt_long_rounded,
              title: 'Transaksi tidak ditemukan',
              message: 'Data transaksi mungkin sudah tidak tersedia.',
            )
          : IndexedStack(
              index: _tab,
              children: [
                _InfoTab(
                  trx: trx,
                  onCancel: () => _cancelTransaction(trx),
                  onReorder: () => _reorder(trx),
                  onEditNote: () => _editNote(trx),
                  onReceipt: () => showReceiptDialog(context, trx),
                ),
                _ProdukTab(trx: trx),
                _RiwayatTab(trx: trx),
              ],
            ),
    );
  }
}

// -----------------------------------------------------------------------------
// INFO TAB
// -----------------------------------------------------------------------------

class _InfoTab extends StatelessWidget {
  const _InfoTab({
    required this.trx,
    required this.onCancel,
    required this.onReorder,
    required this.onEditNote,
    required this.onReceipt,
  });

  final TransactionRecord trx;
  final VoidCallback onCancel;
  final VoidCallback onReorder;
  final VoidCallback onEditNote;
  final VoidCallback onReceipt;

  @override
  Widget build(BuildContext context) {
    const headingGreen = EcoColors.greenHeading;
    return SingleChildScrollView(
      padding: const EdgeInsets.only(bottom: 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 0),
            child: Column(
              children: [
                _InfoValueRow(label: 'Nomor Invoice', value: trx.invoice),
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 7),
                  child: Divider(height: 1, color: Color(0xFFBDBDBD)),
                ),
                _InfoValueRow(
                  label: 'Catatan',
                  value: trx.note.trim().isEmpty ? '-' : trx.note,
                ),
                const SizedBox(height: 8),
              ],
            ),
          ),
          Container(
            color: EcoColors.greenSection,
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const _DetailSectionTitle(
                  icon: Icons.receipt_long_rounded,
                  title: 'RINCIAN',
                  color: headingGreen,
                ),
                const SizedBox(height: 10),
                _GreenRow(
                  label: 'Subtotal',
                  value: formatRupiah(trx.subtotal),
                ),
                if (trx.discountAmount > 0) ...[
                  const SizedBox(height: 8),
                  _GreenRow(
                    label: 'Diskon',
                    value: '-${formatRupiah(trx.discountAmount)}',
                  ),
                ],
                if (trx.shippingFee > 0) ...[
                  const SizedBox(height: 8),
                  _GreenRow(
                    label: 'Pengiriman',
                    value: formatRupiah(trx.shippingFee),
                  ),
                ],
                if (trx.serviceFee > 0) ...[
                  const SizedBox(height: 8),
                  _GreenRow(
                    label: 'Layanan',
                    value: formatRupiah(trx.serviceFee),
                  ),
                ],
                if (trx.taxAmount > 0) ...[
                  const SizedBox(height: 8),
                  _GreenRow(
                    label: trx.taxInclusive ? 'Pajak (Inklusif)' : 'Pajak',
                    value: formatRupiah(trx.taxAmount),
                  ),
                ],
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Total Akhir',
                        style: ecoText(
                          size: 15,
                          weight: FontWeight.w700,
                          color: headingGreen,
                          height: 1.15,
                        ),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: EcoColors.header,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        formatRupiah(trx.total),
                        style: ecoText(
                          size: 16,
                          weight: FontWeight.w700,
                          color: headingGreen,
                          height: 1.15,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 13),
                const _DetailSectionTitle(
                  icon: Icons.credit_card_rounded,
                  title: 'PEMBAYARAN',
                  color: headingGreen,
                ),
                const SizedBox(height: 10),
                _GreenRow(
                  label: 'Total Dibayar',
                  value: formatRupiah(trx.paid),
                ),
                const SizedBox(height: 8),
                _GreenRow(label: 'Kembali', value: formatRupiah(trx.change)),
                const SizedBox(height: 8),
                _GreenRow(label: 'Status', value: trx.status),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _DetailSectionTitle(
                  icon: Icons.account_balance_wallet_rounded,
                  title: trx.isExpense ? 'PENGELUARAN' : 'PENDAPATAN',
                  color: const Color(0xFF666666),
                ),
                const SizedBox(height: 12),
                _IncomeRow(
                  label: 'Total Akhir',
                  value: formatRupiah(trx.total),
                ),
                const SizedBox(height: 8),
                _IncomeRow(
                  label: 'Total Dibayar',
                  value: formatRupiah(trx.paid),
                ),
                const SizedBox(height: 8),
                _IncomeRow(label: 'Harga Modal', value: formatRupiah(trx.cost)),
                const SizedBox(height: 8),
                _IncomeRow(
                  label: 'Laba',
                  value: formatRupiah(trx.profit),
                  bold: true,
                ),
              ],
            ),
          ),
          EcoActionRow(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 16),
            children: [
              EcoActionTile(
                icon: Icons.delete_forever_rounded,
                label: 'Batal',
                labelWeight: FontWeight.w700,
                labelColor: const Color(0xFF666666),
                onTap: onCancel,
              ),
              if (trx.items.isNotEmpty)
                EcoActionTile(
                  icon: Icons.add_shopping_cart_rounded,
                  label: 'Pesan Ulang',
                  labelWeight: FontWeight.w700,
                  labelColor: const Color(0xFF666666),
                  onTap: onReorder,
                ),
              EcoActionTile(
                icon: Icons.edit_rounded,
                label: 'Catatan',
                labelWeight: FontWeight.w700,
                labelColor: const Color(0xFF666666),
                onTap: onEditNote,
              ),
              EcoActionTile(
                icon: Icons.receipt_rounded,
                label: 'Struk',
                labelWeight: FontWeight.w700,
                labelColor: const Color(0xFF666666),
                onTap: onReceipt,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _InfoValueRow extends StatelessWidget {
  const _InfoValueRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Text(
          label,
          style: ecoText(
            size: 15,
            weight: FontWeight.w400,
            color: const Color(0xFF666666),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.right,
            style: ecoText(size: 14.5, color: const Color(0xFF757575)),
          ),
        ),
      ],
    );
  }
}

class _DetailSectionTitle extends StatelessWidget {
  const _DetailSectionTitle({
    required this.icon,
    required this.title,
    required this.color,
  });

  final IconData icon;
  final String title;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 26, color: color),
        const SizedBox(width: 12),
        Text(
          title,
          style: ecoText(size: 20, weight: FontWeight.w700, color: color),
        ),
      ],
    );
  }
}

class _GreenRow extends StatelessWidget {
  const _GreenRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Text(
          label,
          style: ecoText(
            size: 15,
            weight: FontWeight.w700,
            color: EcoColors.greenHeading,
            height: 1.15,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            value,
            textAlign: TextAlign.right,
            style: ecoText(
              size: 15,
              color: EcoColors.greenHeading,
              height: 1.15,
            ),
          ),
        ),
      ],
    );
  }
}

class _IncomeRow extends StatelessWidget {
  const _IncomeRow({
    required this.label,
    required this.value,
    this.bold = false,
  });

  final String label;
  final String value;
  final bool bold;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Text(
          label,
          style: ecoText(
            size: 15,
            weight: FontWeight.w700,
            color: const Color(0xFF666666),
            height: 1.15,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            value,
            textAlign: TextAlign.right,
            style: ecoText(
              size: bold ? 17 : 15.5,
              weight: bold ? FontWeight.w700 : FontWeight.w400,
              color: EcoColors.cyan,
              height: 1.15,
            ),
          ),
        ),
      ],
    );
  }
}

// -----------------------------------------------------------------------------
// PRODUK TAB
// -----------------------------------------------------------------------------

class _ProdukTab extends StatelessWidget {
  const _ProdukTab({required this.trx});

  final TransactionRecord trx;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (trx.isCancelled) ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: const Color(0xFFFDE3E3),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.cancel_rounded,
                    size: 20,
                    color: Color(0xFFB33F3F),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    'Transaksi ini telah dibatalkan',
                    style: ecoText(
                      size: 13.5,
                      weight: FontWeight.w700,
                      color: const Color(0xFFB33F3F),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
          ],
          Container(
            padding: const EdgeInsets.fromLTRB(14, 13, 14, 14),
            decoration: BoxDecoration(
              color: EcoColors.beige,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: EcoColors.beigeBorder, width: 0.8),
            ),
            child: Column(
              children: [
                if (trx.items.isEmpty)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Text(
                      trx.isExpense
                          ? 'Pengeluaran manual tanpa daftar produk.'
                          : 'Pendapatan manual tanpa daftar produk.',
                      textAlign: TextAlign.center,
                      style: ecoText(size: 13.5, color: EcoColors.brown),
                    ),
                  ),
                for (var i = 0; i < trx.items.length; i++)
                  Padding(
                    padding: EdgeInsets.only(
                      bottom: i == trx.items.length - 1 ? 0 : 11,
                    ),
                    child: _DetailItemRow(item: trx.items[i]),
                  ),
                const SizedBox(height: 6),
                const DashedDivider(color: Color(0xFFC4B1A2)),
                const SizedBox(height: 12),
                if (trx.hasAdjustments) ...[
                  _ProdukSummaryRow(
                    label: 'Subtotal',
                    value: formatRupiah(trx.subtotal),
                  ),
                  if (trx.discountAmount > 0)
                    _ProdukSummaryRow(
                      label: 'Diskon',
                      value: '-${formatRupiah(trx.discountAmount)}',
                    ),
                  if (trx.shippingFee > 0)
                    _ProdukSummaryRow(
                      label: 'Pengiriman',
                      value: formatRupiah(trx.shippingFee),
                    ),
                  if (trx.serviceFee > 0)
                    _ProdukSummaryRow(
                      label: 'Layanan',
                      value: formatRupiah(trx.serviceFee),
                    ),
                  if (trx.taxAmount > 0)
                    _ProdukSummaryRow(
                      label: trx.taxInclusive ? 'Pajak (Inklusif)' : 'Pajak',
                      value: formatRupiah(trx.taxAmount),
                    ),
                  const SizedBox(height: 8),
                ],
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Total Akhir',
                        style: ecoText(
                          size: 18.5,
                          color: EcoColors.brown,
                          height: 1.12,
                        ),
                      ),
                    ),
                    Text(
                      formatRupiah(trx.isExpense ? -trx.total : trx.total),
                      style: ecoText(
                        size: 20,
                        weight: FontWeight.w700,
                        color: EcoColors.brown,
                        height: 1.12,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          if (trx.items.isNotEmpty) ...[
            const SizedBox(height: 14),
            Row(
              children: [
                Text(
                  '${trx.totalQty} item',
                  style: ecoText(
                    size: 13.5,
                    weight: FontWeight.w700,
                    color: EcoColors.text,
                  ),
                ),
                const Spacer(),
                Text(
                  '${trx.items.length} jenis produk',
                  style: ecoText(size: 13, color: EcoColors.text),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _ProdukSummaryRow extends StatelessWidget {
  const _ProdukSummaryRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: ecoText(
                size: 14,
                color: EcoColors.brown,
                height: 1.15,
              ),
            ),
          ),
          Text(
            value,
            style: ecoText(
              size: 14,
              weight: FontWeight.w700,
              color: EcoColors.brown,
              height: 1.15,
            ),
          ),
        ],
      ),
    );
  }
}

class _DetailItemRow extends StatelessWidget {
  const _DetailItemRow({required this.item});

  final CartItem item;

  @override
  Widget build(BuildContext context) {
    const brown = EcoColors.brown;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                item.product.name,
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
                '${item.product.category} \u00B7 ${formatRupiah(item.product.price)}',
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
        const SizedBox(width: 4),
        SizedBox(
          width: 52,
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
        const SizedBox(width: 4),
        SizedBox(
          width: 96,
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

// -----------------------------------------------------------------------------
// RIWAYAT TAB
// -----------------------------------------------------------------------------

class _RiwayatTab extends StatelessWidget {
  const _RiwayatTab({required this.trx});

  final TransactionRecord trx;

  @override
  Widget build(BuildContext context) {
    final createdAt = formatTanggalWaktu(trx.createdAt);
    final entries = <_HistoryEntry>[
      _HistoryEntry(
        icon: Icons.receipt_long_rounded,
        title: 'Transaksi dibuat',
        subtitle: 'Invoice ${trx.invoice}',
        time: createdAt,
        color: EcoColors.blueGray,
      ),
      _HistoryEntry(
        icon: Icons.payments_rounded,
        title: 'Pembayaran ${trx.method}',
        subtitle:
            'Dibayar ${formatRupiah(trx.paid)} · Kembali ${formatRupiah(trx.change)}',
        time: createdAt,
        color: EcoColors.cyan,
      ),
      if (trx.isCancelled)
        _HistoryEntry(
          icon: Icons.cancel_rounded,
          title: 'Transaksi dibatalkan',
          subtitle: trx.note.trim().isEmpty
              ? 'Dibatalkan oleh pengguna'
              : trx.note,
          time: createdAt,
          color: const Color(0xFFD9534F),
        )
      else
        _HistoryEntry(
          icon: Icons.check_circle_rounded,
          title: 'Transaksi ${trx.status.toLowerCase()}',
          subtitle: trx.method == 'Cash'
              ? 'Pembayaran tunai diterima'
              : 'Pembayaran melalui ${trx.method}',
          time: createdAt,
          color: EcoColors.greenDeep,
        ),
    ];

    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 24),
      children: [
        Container(
          padding: const EdgeInsets.fromLTRB(14, 6, 14, 6),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: const Color(0xFFECECEC)),
          ),
          child: Column(
            children: [
              for (var i = 0; i < entries.length; i++)
                _HistoryTile(
                  entry: entries[i],
                  isLast: i == entries.length - 1,
                ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Text(
          'Riwayat ini tersimpan lokal selama aplikasi demo berjalan.',
          style: ecoText(size: 12, color: EcoColors.textSoft),
        ),
      ],
    );
  }
}

class _HistoryEntry {
  const _HistoryEntry({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.time,
    required this.color,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final String time;
  final Color color;
}

class _HistoryTile extends StatelessWidget {
  const _HistoryTile({required this.entry, required this.isLast});

  final _HistoryEntry entry;
  final bool isLast;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: isLast ? 0 : 6, top: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Column(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: entry.color.withValues(alpha: 0.12),
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: Icon(entry.icon, size: 21, color: entry.color),
              ),
              if (!isLast)
                Container(
                  width: 2,
                  height: 38,
                  margin: const EdgeInsets.symmetric(vertical: 2),
                  color: const Color(0xFFE7E7E7),
                ),
            ],
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(top: 1, bottom: 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          entry.title,
                          style: ecoText(
                            size: 14.5,
                            weight: FontWeight.w700,
                            color: const Color(0xFF5C5C5C),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        entry.time,
                        style: ecoText(size: 11, color: EcoColors.textFaint),
                      ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    entry.subtitle,
                    style: ecoText(
                      size: 12.5,
                      color: EcoColors.text,
                      height: 1.25,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
