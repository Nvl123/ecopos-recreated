import 'package:flutter/material.dart';

import '../models.dart';
import '../state.dart';
import '../theme.dart';
import '../utils/format.dart';
import '../widgets/artwork.dart';
import '../widgets/common.dart';
import 'export_data_screen.dart';
import 'transaction_detail_screen.dart';
import 'transaction_filter_screen.dart';

/// Hari Ini tab: transaction & expense history with search, export, and filter.
class TodayScreen extends StatefulWidget {
  const TodayScreen({super.key});

  @override
  State<TodayScreen> createState() => _TodayScreenState();
}

class _TodayScreenState extends State<TodayScreen> {
  final TextEditingController _searchController = TextEditingController();
  String _query = '';
  TransactionFilter _filter = const TransactionFilter();

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _openExport() {
    Navigator.of(
      context,
    ).push(MaterialPageRoute<void>(builder: (_) => const ExportDataScreen()));
  }

  Future<void> _openFilter() async {
    final result = await Navigator.of(context).push<TransactionFilter>(
      MaterialPageRoute<TransactionFilter>(
        builder: (_) => TransactionFilterScreen(initialFilter: _filter),
      ),
    );
    if (result != null && mounted) {
      setState(() => _filter = result);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = EcoScope.of(context);
    final now = DateTime.now();
    final (start, end) = _filter.dateRange(now);
    final query = _query.trim().toLowerCase();

    final transactions = state.transactions.where((trx) {
      final isExpense = trx.isExpense;
      if (isExpense && !_filter.showPengeluaran) return false;
      if (!isExpense && !_filter.showTransaksi) return false;
      if (!isWithinDays(trx.createdAt, start, end)) return false;
      if (trx.isCancelled) {
        if (!_filter.showBatal) return false;
        if (state.hideCancelled && !_filter.userCustomized) return false;
      } else if (trx.isPaidOff) {
        if (!_filter.showLunas) return false;
      } else {
        if (!_filter.showBelumLunas) return false;
      }
      if (query.isEmpty) return true;
      final haystack = [
        trx.invoice,
        trx.note,
        trx.method,
        isExpense ? 'pengeluaran' : 'transaksi',
        ...trx.items.map(
          (item) =>
              '${item.product.name} ${item.product.sku} ${item.product.category}',
        ),
      ].join(' ').toLowerCase();
      return haystack.contains(query);
    }).toList();

    transactions.sort((a, b) => b.createdAt.compareTo(a.createdAt));

    final grouped = <DateTime, List<TransactionRecord>>{};
    for (final trx in transactions) {
      final day = DateTime(
        trx.createdAt.year,
        trx.createdAt.month,
        trx.createdAt.day,
      );
      grouped.putIfAbsent(day, () => []).add(trx);
    }
    final sortedDays = grouped.keys.toList()..sort((a, b) => b.compareTo(a));

    return Column(
      children: [
        ColoredBox(
          color: EcoColors.header,
          child: Column(
            children: [
              EcoAppBar(
                title: _filter.headerTitle,
                subtitle: _filter.headerSubtitle,
                actions: [
                  EcoIconButton(
                    icon: Icons.download_rounded,
                    tooltip: 'Ekspor data',
                    onTap: _openExport,
                  ),
                  EcoIconButton(
                    icon: Icons.tune_rounded,
                    tooltip: 'Saring transaksi',
                    onTap: _openFilter,
                  ),
                ],
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
                child: EcoSearchField(
                  controller: _searchController,
                  hint: 'Invoice / SKU / Catatan',
                  onChanged: (value) => setState(() => _query = value),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: ColoredBox(
            color: EcoColors.bg,
            child: transactions.isEmpty
                ? Align(
                    alignment: const Alignment(0, -0.14),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const TransactionEmptyIllustration(width: 126),
                        const SizedBox(height: 16),
                        Text(
                          query.isEmpty
                              ? 'Tidak ada transaksi'
                              : 'Transaksi tidak ditemukan',
                          style: ecoText(size: 16, color: EcoColors.text),
                        ),
                      ],
                    ),
                  )
                : ListView(
                    padding: const EdgeInsets.only(bottom: 24),
                    children: [
                      for (final day in sortedDays) ...[
                        _DateGroupStrip(date: day, count: grouped[day]!.length),
                        ColoredBox(
                          color: Colors.white,
                          child: Column(
                            children: [
                              for (var i = 0; i < grouped[day]!.length; i++)
                                _TransactionListRow(
                                  transaction: grouped[day]![i],
                                  showDivider: i != grouped[day]!.length - 1,
                                  onTap: () {
                                    Navigator.of(context).push(
                                      MaterialPageRoute<void>(
                                        builder: (_) => TransactionDetailScreen(
                                          transactionId: grouped[day]![i].id,
                                        ),
                                      ),
                                    );
                                  },
                                ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
          ),
        ),
      ],
    );
  }
}

class _DateGroupStrip extends StatelessWidget {
  const _DateGroupStrip({required this.date, required this.count});

  final DateTime date;
  final int count;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 8),
      color: EcoColors.bg,
      child: Row(
        children: [
          Text(
            formatHariTanggal(date),
            style: ecoText(
              size: 12.5,
              weight: FontWeight.w700,
              color: const Color(0xFF7A7A7A),
            ),
          ),
          const Spacer(),
          Text(
            '$count transaksi',
            style: ecoText(size: 12, color: EcoColors.textSoft),
          ),
        ],
      ),
    );
  }
}

class _TransactionListRow extends StatelessWidget {
  const _TransactionListRow({
    required this.transaction,
    required this.showDivider,
    required this.onTap,
  });

  final TransactionRecord transaction;
  final bool showDivider;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cancelled = transaction.isCancelled;
    final isExpense = transaction.isExpense;
    final accentColor = cancelled || isExpense
        ? const Color(0xFFB33F3F)
        : EcoColors.greenDeep;
    final iconBackground = cancelled || isExpense
        ? const Color(0xFFFDE3E3)
        : EcoColors.greenPale;
    final icon = cancelled
        ? Icons.cancel_outlined
        : (isExpense
              ? Icons.receipt_long_rounded
              : (transaction.isManual
                    ? Icons.monetization_on_rounded
                    : Icons.receipt_long_rounded));
    final note = transaction.note.trim();
    final itemSummary = transaction.items
        .take(2)
        .map((item) => '${item.displayName} ×${formatQty(item.qty)}')
        .join(', ');
    final extra = transaction.items.length - 2;
    final fallbackSubtitle = transaction.items.isEmpty
        ? (isExpense ? 'Pengeluaran manual' : 'Pendapatan manual')
        : (extra > 0 ? '$itemSummary +$extra' : itemSummary);
    final subtitleText = note.isNotEmpty ? note : fallbackSubtitle;
    final statusLabel = isExpense && !cancelled
        ? 'PENGELUARAN'
        : transaction.status;
    final useDecimal = EcoScope.of(context).useDecimal;
    final amount = formatRupiah(
      isExpense ? -transaction.total : transaction.total,
      useDecimal: useDecimal,
    );
    final bottomRightLabel = transaction.items.isEmpty
        ? transaction.method
        : '${formatQty(transaction.totalQty)} item';

    return Column(
      children: [
        Material(
          color: Colors.white,
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: iconBackground,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    alignment: Alignment.center,
                    child: Icon(icon, size: 21, color: accentColor),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                transaction.invoice,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: ecoText(
                                  size: 14,
                                  weight: FontWeight.w700,
                                  color: const Color(0xFF5A5A5A),
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: iconBackground,
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: Text(
                                statusLabel,
                                style: ecoText(
                                  size: 9.5,
                                  weight: FontWeight.w700,
                                  color: accentColor,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 3),
                        Text(
                          '${transaction.timeLabel} · ${transaction.method}',
                          style: ecoText(size: 12, color: EcoColors.textSoft),
                        ),
                        if (subtitleText.isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text(
                            subtitleText,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: ecoText(
                              size: 12.2,
                              color: const Color(0xFF757575),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        amount,
                        style: ecoText(
                          size: 14.5,
                          weight: FontWeight.w700,
                          color: cancelled
                              ? EcoColors.textFaint
                              : (isExpense
                                    ? const Color(0xFFB33F3F)
                                    : EcoColors.cyan),
                          decoration: cancelled
                              ? TextDecoration.lineThrough
                              : null,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        bottomRightLabel,
                        style: ecoText(size: 11.5, color: EcoColors.textSoft),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
        if (showDivider)
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 14),
            child: Divider(height: 1, color: Color(0xFFEAEAEA)),
          ),
      ],
    );
  }
}
