import 'package:flutter/material.dart';

import '../models.dart';
import '../state.dart';
import '../theme.dart';
import '../utils/format.dart';
import '../widgets/common.dart';

enum ReportPeriod { today, lastWeek, thisMonth }

class ReportScreen extends StatefulWidget {
  const ReportScreen({super.key});

  @override
  State<ReportScreen> createState() => _ReportScreenState();
}

class _ReportScreenState extends State<ReportScreen> {
  ReportPeriod _period = ReportPeriod.lastWeek;

  String _titleFor(ReportPeriod period) {
    switch (period) {
      case ReportPeriod.today:
        return 'Hari Ini';
      case ReportPeriod.lastWeek:
        return 'Minggu Lalu';
      case ReportPeriod.thisMonth:
        return 'Bulan Ini';
    }
  }

  String _labelFor(ReportPeriod period) => _titleFor(period);

  Future<void> _choosePeriod() async {
    final selected = await showModalBottomSheet<ReportPeriod>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => EcoSheetShell(
        padding: const EdgeInsets.fromLTRB(18, 2, 18, 18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Pilih Periode Laporan',
              style: ecoText(
                size: 17,
                weight: FontWeight.w700,
                color: const Color(0xFF4D4D4D),
              ),
            ),
            const SizedBox(height: 8),
            for (final period in ReportPeriod.values)
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: Icon(
                  _period == period
                      ? Icons.radio_button_checked_rounded
                      : Icons.radio_button_off_rounded,
                  color: _period == period
                      ? EcoColors.greenDeep
                      : EcoColors.textSoft,
                ),
                title: Text(
                  _labelFor(period),
                  style: ecoText(
                    size: 14.5,
                    weight: _period == period
                        ? FontWeight.w700
                        : FontWeight.w400,
                    color: EcoColors.textDark,
                  ),
                ),
                onTap: () => Navigator.of(ctx).pop(period),
              ),
          ],
        ),
      ),
    );
    if (selected != null && mounted) {
      setState(() => _period = selected);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = EcoScope.of(context);
    final now = DateTime.now();

    late DateTime start;
    late DateTime end;
    switch (_period) {
      case ReportPeriod.today:
        start = DateTime(now.year, now.month, now.day);
        end = start;
        break;
      case ReportPeriod.lastWeek:
        final thisWeek = startOfWeek(now);
        start = DateTime(thisWeek.year, thisWeek.month, thisWeek.day - 7);
        end = DateTime(thisWeek.year, thisWeek.month, thisWeek.day - 1);
        break;
      case ReportPeriod.thisMonth:
        start = DateTime(now.year, now.month, 1);
        end = DateTime(now.year, now.month + 1, 0);
        break;
    }

    final filtered = state.transactions
        .where(
          (trx) => !trx.isCancelled && isWithinDays(trx.createdAt, start, end),
        )
        .toList();

    final count = filtered.length;
    final revenue = filtered
        .where((trx) => trx.isIncome)
        .fold<int>(0, (sum, trx) => sum + trx.revenue);
    final expense = filtered
        .where((trx) => trx.isExpense)
        .fold<int>(0, (sum, trx) => sum + trx.total);
    final totalCost = filtered
        .where((trx) => trx.isIncome)
        .fold<int>(0, (sum, trx) => sum + trx.cost);
    final profit = revenue - totalCost - expense;
    final unsettled = filtered
        .where((trx) => trx.isIncome && !trx.isPaidOff)
        .fold<int>(0, (sum, trx) => sum + (trx.total - trx.paid));

    final productTotals = <String, _ProductAgg>{};
    final categoryTotals = <String, int>{};
    for (final trx in filtered) {
      if (trx.isExpense) continue;
      for (final item in trx.items) {
        productTotals.putIfAbsent(
            item.product.id,
            () => _ProductAgg(product: item.product),
          )
          ..qty += item.qty
          ..revenue += item.subtotal;
        categoryTotals.update(
          item.product.category,
          (value) => value + item.subtotal,
          ifAbsent: () => item.subtotal,
        );
      }
    }
    final topProducts = productTotals.values.toList()
      ..sort((a, b) => b.qty.compareTo(a.qty));
    final topCategories = categoryTotals.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    return Column(
      children: [
        ColoredBox(
          color: EcoColors.header,
          child: EcoAppBar(
            title: _titleFor(_period),
            subtitle: formatTanggalRange(start, end),
            actions: [
              EcoIconButton(
                icon: Icons.tune_rounded,
                tooltip: 'Pilih periode laporan',
                onTap: _choosePeriod,
              ),
            ],
          ),
        ),
        Expanded(
          child: ColoredBox(
            color: EcoColors.bg,
            child: SingleChildScrollView(
              padding: const EdgeInsets.only(bottom: 28),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _SummaryCard(
                    count: count,
                    unsettled: unsettled,
                    revenue: revenue,
                    expense: expense,
                    profit: profit,
                    onTapEntry: (label, value) =>
                        showEcoSnack(context, '$label: $value'),
                  ),
                  if (topProducts.isEmpty)
                    _EmptySection(
                      icon: Icons.inventory_2_rounded,
                      title: 'PRODUK TERLAKU',
                      onTapHeader: () => showEcoSnack(
                        context,
                        'Belum ada produk terjual pada periode ini',
                      ),
                    )
                  else
                    _DataSection(
                      icon: Icons.inventory_2_rounded,
                      title: 'PRODUK TERLAKU',
                      onTapHeader: () => showEcoSnack(
                        context,
                        '${topProducts.length} produk terjual pada periode ini',
                      ),
                      child: _ProductRankList(products: topProducts),
                    ),
                  if (topCategories.isEmpty)
                    _EmptySection(
                      icon: Icons.category_rounded,
                      title: 'KATEGORI TERLAKU',
                      onTapHeader: () => showEcoSnack(
                        context,
                        'Belum ada kategori terjual pada periode ini',
                      ),
                    )
                  else
                    _DataSection(
                      icon: Icons.category_rounded,
                      title: 'KATEGORI TERLAKU',
                      onTapHeader: () => showEcoSnack(
                        context,
                        '${topCategories.length} kategori terjual pada periode ini',
                      ),
                      child: _CategoryRankList(categories: topCategories),
                    ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _ProductAgg {
  _ProductAgg({required this.product});

  final Product product;
  int qty = 0;
  int revenue = 0;
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({
    required this.count,
    required this.unsettled,
    required this.revenue,
    required this.expense,
    required this.profit,
    required this.onTapEntry,
  });

  final int count;
  final int unsettled;
  final int revenue;
  final int expense;
  final int profit;
  final void Function(String label, String value) onTapEntry;

  @override
  Widget build(BuildContext context) {
    final entries = <_SummaryEntry>[
      _SummaryEntry('Transaksi', '$count', EcoColors.text),
      _SummaryEntry('Unsettled', formatRupiah(unsettled), EcoColors.text),
      _SummaryEntry('Pendapatan', formatRupiah(revenue), EcoColors.cyan),
      _SummaryEntry('Pengeluaran', formatRupiah(expense), EcoColors.red),
      _SummaryEntry('Laba', formatRupiah(profit), EcoColors.cyan),
    ];

    return Container(
      height: 281,
      margin: const EdgeInsets.fromLTRB(14.5, 14.5, 14.5, 0),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFEDEDED)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x08000000),
            blurRadius: 10,
            offset: Offset(0, 3),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          for (var i = 0; i < entries.length; i++) ...[
            Expanded(
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  onTap: () => onTapEntry(entries[i].label, entries[i].value),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                entries[i].label,
                                style: ecoText(
                                  size: 11.5,
                                  color: const Color(0xFF757575),
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                entries[i].value,
                                style: ecoText(
                                  size: 20,
                                  weight: FontWeight.w700,
                                  color: entries[i].color,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const Icon(
                          Icons.chevron_right_rounded,
                          size: 26,
                          color: Color(0xFF6E6E6E),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            if (i != entries.length - 1)
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 14),
                child: Divider(
                  height: 1,
                  thickness: 1,
                  color: Color(0xFFE7E7E7),
                ),
              ),
          ],
        ],
      ),
    );
  }
}

class _SummaryEntry {
  const _SummaryEntry(this.label, this.value, this.color);

  final String label;
  final String value;
  final Color color;
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({
    required this.icon,
    required this.title,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: SizedBox(
        height: 30,
        child: Row(
          children: [
            Icon(icon, size: 23, color: EcoColors.text),
            const SizedBox(width: 13),
            Expanded(
              child: Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: ecoText(
                  size: 20,
                  weight: FontWeight.w700,
                  color: EcoColors.text,
                ),
              ),
            ),
            const Icon(
              Icons.keyboard_double_arrow_right_rounded,
              size: 24,
              color: Color(0xFF666666),
            ),
          ],
        ),
      ),
    );
  }
}

class _EmptySection extends StatelessWidget {
  const _EmptySection({
    required this.icon,
    required this.title,
    required this.onTapHeader,
  });

  final IconData icon;
  final String title;
  final VoidCallback onTapHeader;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14.5),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 10),
          _SectionHeader(icon: icon, title: title, onTap: onTapHeader),
          const SizedBox(height: 14),
          Container(
            height: 96,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: const Color(0xFFEDEDED)),
            ),
            child: Text(
              'Tidak Ada Data',
              style: ecoText(size: 16, color: EcoColors.text),
            ),
          ),
        ],
      ),
    );
  }
}

class _DataSection extends StatelessWidget {
  const _DataSection({
    required this.icon,
    required this.title,
    required this.onTapHeader,
    required this.child,
  });

  final IconData icon;
  final String title;
  final VoidCallback onTapHeader;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14.5),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 10),
          _SectionHeader(icon: icon, title: title, onTap: onTapHeader),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: const Color(0xFFEDEDED)),
            ),
            child: child,
          ),
        ],
      ),
    );
  }
}

class _ProductRankList extends StatelessWidget {
  const _ProductRankList({required this.products});

  final List<_ProductAgg> products;

  @override
  Widget build(BuildContext context) {
    final topQty = products.isEmpty ? 1 : products.first.qty;
    return Column(
      children: [
        for (final agg in products.take(5))
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        agg.product.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: ecoText(
                          size: 14,
                          weight: FontWeight.w700,
                          color: const Color(0xFF666666),
                        ),
                      ),
                      const SizedBox(height: 5),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: LinearProgressIndicator(
                          value: agg.qty / topQty,
                          minHeight: 6,
                          backgroundColor: EcoColors.blueLight,
                          valueColor: const AlwaysStoppedAnimation<Color>(
                            EcoColors.green,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      '${agg.qty} terjual',
                      style: ecoText(
                        size: 12.5,
                        weight: FontWeight.w700,
                        color: EcoColors.text,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      formatRupiah(agg.revenue),
                      style: ecoText(
                        size: 12,
                        color: EcoColors.cyan,
                        weight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _CategoryRankList extends StatelessWidget {
  const _CategoryRankList({required this.categories});

  final List<MapEntry<String, int>> categories;

  @override
  Widget build(BuildContext context) {
    final total = categories.fold<int>(0, (sum, entry) => sum + entry.value);
    return Column(
      children: [
        for (final entry in categories.take(5))
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 9),
            child: Row(
              children: [
                Container(
                  width: 10,
                  height: 10,
                  decoration: BoxDecoration(
                    color: categoryColor(entry.key),
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    entry.key,
                    style: ecoText(
                      size: 14,
                      weight: FontWeight.w700,
                      color: const Color(0xFF666666),
                    ),
                  ),
                ),
                Text(
                  '${total == 0 ? 0 : (entry.value * 100 / total).round()}%',
                  style: ecoText(
                    size: 12.5,
                    color: EcoColors.text,
                    weight: FontWeight.w700,
                  ),
                ),
                const SizedBox(width: 12),
                SizedBox(
                  width: 92,
                  child: Text(
                    formatRupiah(entry.value),
                    textAlign: TextAlign.right,
                    style: ecoText(
                      size: 12.5,
                      color: EcoColors.cyan,
                      weight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
