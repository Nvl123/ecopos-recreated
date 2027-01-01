import 'package:flutter/material.dart';

import '../domain/report_calculator.dart';
import '../models.dart';
import '../state.dart';
import '../theme.dart';
import '../utils/format.dart';
import '../widgets/common.dart';
import 'transaction_detail_screen.dart';

export '../domain/report_calculator.dart' show ReportPeriod;

class ReportScreen extends StatefulWidget {
  const ReportScreen({super.key});

  @override
  State<ReportScreen> createState() => _ReportScreenState();
}

class _ReportScreenState extends State<ReportScreen> {
  ReportPeriod _period = ReportPeriod.lastWeek;
  late DateTime _customStart;
  late DateTime _customEnd;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _customEnd = DateTime(now.year, now.month, now.day);
    _customStart = DateTime(now.year, now.month, now.day - 6);
  }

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
                  ReportCalculator.titleFor(period),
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
    if (selected == null || !mounted) return;
    if (selected == ReportPeriod.custom) {
      await _pickCustomRange();
      return;
    }
    setState(() => _period = selected);
  }

  Future<void> _pickCustomRange() async {
    final picked = await showModalBottomSheet<({DateTime start, DateTime end})>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _CustomRangeSheet(
        initialStart: _customStart,
        initialEnd: _customEnd,
      ),
    );
    if (picked == null || !mounted) return;
    setState(() {
      _period = ReportPeriod.custom;
      _customStart = picked.start;
      _customEnd = picked.end;
    });
  }

  void _openTransactions(
    String title,
    String subtitle,
    List<TransactionRecord> items,
  ) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ReportTransactionsScreen(
          title: title,
          subtitle: subtitle,
          transactions: items,
        ),
      ),
    );
  }

  void _openTopProducts(ReportSummary summary) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ReportTopProductsScreen(
          subtitle: summary.range.subtitle,
          products: summary.topProducts,
        ),
      ),
    );
  }

  void _openTopCategories(ReportSummary summary) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ReportTopCategoriesScreen(
          subtitle: summary.range.subtitle,
          categories: summary.topCategories,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = EcoScope.of(context);
    final range = ReportCalculator.resolveRange(
      period: _period,
      now: DateTime.now(),
      customStart: _customStart,
      customEnd: _customEnd,
    );
    final summary = ReportCalculator.compute(
      transactions: state.transactions,
      range: range,
    );

    return Column(
      children: [
        ColoredBox(
          color: EcoColors.header,
          child: EcoAppBar(
            title: range.title,
            subtitle: range.subtitle,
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
                    summary: summary,
                    useDecimal: state.useDecimal,
                    onTapMetric: (label) {
                      switch (label) {
                        case 'Unsettled':
                          _openTransactions(
                            'Unsettled',
                            range.subtitle,
                            summary.unsettledTransactions,
                          );
                          break;
                        case 'Pendapatan':
                          _openTransactions(
                            'Pendapatan',
                            range.subtitle,
                            summary.incomeTransactions,
                          );
                          break;
                        case 'Pengeluaran':
                          _openTransactions(
                            'Pengeluaran',
                            range.subtitle,
                            summary.expenseTransactions,
                          );
                          break;
                        case 'Laba':
                        case 'Transaksi':
                        default:
                          _openTransactions(
                            label,
                            range.subtitle,
                            summary.transactions,
                          );
                      }
                    },
                  ),
                  if (summary.topProducts.isEmpty)
                    _EmptySection(
                      icon: Icons.inventory_2_rounded,
                      title: 'PRODUK TERLAKU',
                      onTapHeader: () => _openTopProducts(summary),
                    )
                  else
                    _DataSection(
                      icon: Icons.inventory_2_rounded,
                      title: 'PRODUK TERLAKU',
                      onTapHeader: () => _openTopProducts(summary),
                      child: _ProductRankList(
                        products: summary.topProducts,
                        useDecimal: state.useDecimal,
                        onTap: () => _openTopProducts(summary),
                      ),
                    ),
                  if (summary.topCategories.isEmpty)
                    _EmptySection(
                      icon: Icons.category_rounded,
                      title: 'KATEGORI TERLAKU',
                      onTapHeader: () => _openTopCategories(summary),
                    )
                  else
                    _DataSection(
                      icon: Icons.category_rounded,
                      title: 'KATEGORI TERLAKU',
                      onTapHeader: () => _openTopCategories(summary),
                      child: _CategoryRankList(
                        categories: summary.topCategories,
                        useDecimal: state.useDecimal,
                        colorForCategory: state.colorForCategory,
                        onTap: () => _openTopCategories(summary),
                      ),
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

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({
    required this.summary,
    required this.useDecimal,
    required this.onTapMetric,
  });

  final ReportSummary summary;
  final bool useDecimal;
  final ValueChanged<String> onTapMetric;

  @override
  Widget build(BuildContext context) {
    final entries = <_SummaryEntry>[
      _SummaryEntry('Transaksi', '${summary.transactionCount}', EcoColors.text),
      _SummaryEntry(
        'Unsettled',
        formatRupiah(summary.unsettledAmount, useDecimal: useDecimal),
        EcoColors.text,
      ),
      _SummaryEntry(
        'Pendapatan',
        formatRupiah(summary.revenue, useDecimal: useDecimal),
        EcoColors.cyan,
      ),
      _SummaryEntry(
        'Pengeluaran',
        formatRupiah(summary.expense, useDecimal: useDecimal),
        EcoColors.red,
      ),
      _SummaryEntry(
        'Laba',
        formatRupiah(summary.profit, useDecimal: useDecimal),
        EcoColors.cyan,
      ),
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
                  onTap: () => onTapMetric(entries[i].label),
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
  const _ProductRankList({
    required this.products,
    required this.useDecimal,
    required this.onTap,
  });

  final List<ProductSalesRank> products;
  final bool useDecimal;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final topQty = products.isEmpty || products.first.qty <= 0
        ? 1.0
        : products.first.qty;
    return InkWell(
      onTap: onTap,
      child: Column(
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
                          agg.name,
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
                            value: (agg.qty / topQty).clamp(0.0, 1.0),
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
                        '${formatQty(agg.qty)} terjual',
                        style: ecoText(
                          size: 12.5,
                          weight: FontWeight.w700,
                          color: EcoColors.text,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        formatRupiah(agg.revenue, useDecimal: useDecimal),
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
      ),
    );
  }
}

class _CategoryRankList extends StatelessWidget {
  const _CategoryRankList({
    required this.categories,
    required this.useDecimal,
    required this.colorForCategory,
    required this.onTap,
  });

  final List<CategorySalesRank> categories;
  final bool useDecimal;
  final Color Function(String name) colorForCategory;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Column(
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
                      color: colorForCategory(entry.category),
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      entry.category,
                      style: ecoText(
                        size: 14,
                        weight: FontWeight.w700,
                        color: const Color(0xFF666666),
                      ),
                    ),
                  ),
                  Text(
                    '${entry.sharePercent.round()}%',
                    style: ecoText(
                      size: 12.5,
                      color: EcoColors.text,
                      weight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(width: 12),
                  SizedBox(
                    width: 96,
                    child: Text(
                      formatRupiah(entry.revenue, useDecimal: useDecimal),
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
      ),
    );
  }
}

class _CustomRangeSheet extends StatefulWidget {
  const _CustomRangeSheet({
    required this.initialStart,
    required this.initialEnd,
  });

  final DateTime initialStart;
  final DateTime initialEnd;

  @override
  State<_CustomRangeSheet> createState() => _CustomRangeSheetState();
}

class _CustomRangeSheetState extends State<_CustomRangeSheet> {
  late DateTime _start = widget.initialStart;
  late DateTime _end = widget.initialEnd;

  Future<void> _pickDate({required bool isStart}) async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: isStart ? _start : _end,
      firstDate: DateTime(2020),
      lastDate: DateTime(now.year + 2, 12, 31),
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
        _start = picked;
        if (_end.isBefore(_start)) _end = _start;
      } else {
        _end = picked;
        if (_start.isAfter(_end)) _start = _end;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return EcoSheetShell(
      padding: const EdgeInsets.fromLTRB(18, 4, 18, 18),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Atur Rentang Laporan',
            style: ecoText(
              size: 17.5,
              weight: FontWeight.w700,
              color: const Color(0xFF4D4D4D),
            ),
          ),
          const SizedBox(height: 12),
          _DateFieldButton(
            label: 'Tanggal Awal',
            value: formatTanggal(_start),
            onTap: () => _pickDate(isStart: true),
          ),
          const SizedBox(height: 10),
          _DateFieldButton(
            label: 'Tanggal Akhir',
            value: formatTanggal(_end),
            onTap: () => _pickDate(isStart: false),
          ),
          const SizedBox(height: 16),
          EcoPillButton(
            label: 'TERAPKAN',
            height: 44,
            onTap: () => Navigator.of(context).pop((start: _start, end: _end)),
          ),
        ],
      ),
    );
  }
}

class _DateFieldButton extends StatelessWidget {
  const _DateFieldButton({
    required this.label,
    required this.value,
    required this.onTap,
  });

  final String label;
  final String value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: ecoText(
            size: 13.5,
            weight: FontWeight.w700,
            color: const Color(0xFF666666),
          ),
        ),
        const SizedBox(height: 6),
        EcoOutlinedField(
          onTap: onTap,
          child: Row(
            children: [
              const Icon(
                Icons.calendar_today_rounded,
                size: 19,
                color: Color(0xFF757575),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  value,
                  style: ecoText(size: 14.5, color: EcoColors.textDark),
                ),
              ),
              const Icon(
                Icons.keyboard_arrow_down_rounded,
                size: 22,
                color: Color(0xFF757575),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Drill-down daftar transaksi untuk satu metrik Laporan.
class ReportTransactionsScreen extends StatelessWidget {
  const ReportTransactionsScreen({
    super.key,
    required this.title,
    required this.subtitle,
    required this.transactions,
  });

  final String title;
  final String subtitle;
  final List<TransactionRecord> transactions;

  @override
  Widget build(BuildContext context) {
    final useDecimal = EcoScope.of(context).useDecimal;
    return EcoScaffold(
      header: EcoAppBar(
        title: title,
        subtitle: subtitle,
        leading: EcoIconButton(
          icon: Icons.arrow_back_rounded,
          tooltip: 'Kembali',
          onTap: () => Navigator.of(context).maybePop(),
        ),
      ),
      body: transactions.isEmpty
          ? const EcoEmptyPlaceholder(
              icon: Icons.receipt_long_outlined,
              title: 'Tidak Ada Data',
              message: 'Belum ada transaksi untuk kategori laporan ini.',
            )
          : ListView.separated(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 24),
              itemCount: transactions.length,
              separatorBuilder: (_, _) => const SizedBox(height: 8),
              itemBuilder: (context, index) {
                final trx = transactions[index];
                final isExpense = trx.isExpense;
                final value = isExpense ? -trx.total : trx.total;
                return Material(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) =>
                            TransactionDetailScreen(transactionId: trx.id),
                      ),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  trx.invoice,
                                  style: ecoText(
                                    size: 14,
                                    weight: FontWeight.w700,
                                    color: EcoColors.textDark,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '${formatTanggal(trx.createdAt)} · ${trx.method} · ${trx.status}',
                                  style: ecoText(
                                    size: 12,
                                    color: EcoColors.textSoft,
                                  ),
                                ),
                                if (trx.isUnpaid) ...[
                                  const SizedBox(height: 2),
                                  Text(
                                    'Sisa ${formatRupiah(trx.remaining, useDecimal: useDecimal)}',
                                    style: ecoText(
                                      size: 12,
                                      weight: FontWeight.w700,
                                      color: const Color(0xFFD97706),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                          Text(
                            formatRupiah(value, useDecimal: useDecimal),
                            style: ecoText(
                              size: 14,
                              weight: FontWeight.w700,
                              color: isExpense
                                  ? const Color(0xFFB33F3F)
                                  : EcoColors.cyan,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
    );
  }
}

enum _ProductSort { qty, revenue, profit }

/// Drill-down seluruh produk terlaku pada periode laporan.
class ReportTopProductsScreen extends StatefulWidget {
  const ReportTopProductsScreen({
    super.key,
    required this.subtitle,
    required this.products,
  });

  final String subtitle;
  final List<ProductSalesRank> products;

  @override
  State<ReportTopProductsScreen> createState() =>
      _ReportTopProductsScreenState();
}

class _ReportTopProductsScreenState extends State<ReportTopProductsScreen> {
  final TextEditingController _searchController = TextEditingController();
  String _query = '';
  _ProductSort _sort = _ProductSort.qty;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final useDecimal = EcoScope.of(context).useDecimal;
    final q = _query.trim().toLowerCase();
    final filtered = widget.products.where((p) {
      if (q.isEmpty) return true;
      return p.name.toLowerCase().contains(q) ||
          p.category.toLowerCase().contains(q);
    }).toList();

    filtered.sort((a, b) {
      switch (_sort) {
        case _ProductSort.revenue:
          return b.revenue.compareTo(a.revenue);
        case _ProductSort.profit:
          return b.profit.compareTo(a.profit);
        case _ProductSort.qty:
          final byQty = b.qty.compareTo(a.qty);
          if (byQty != 0) return byQty;
          return b.revenue.compareTo(a.revenue);
      }
    });

    return EcoScaffold(
      header: ColoredBox(
        color: EcoColors.header,
        child: Column(
          children: [
            EcoAppBar(
              title: 'Produk Terlaku',
              subtitle: widget.subtitle,
              leading: EcoIconButton(
                icon: Icons.arrow_back_rounded,
                tooltip: 'Kembali',
                onTap: () => Navigator.of(context).maybePop(),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
              child: EcoSearchField(
                controller: _searchController,
                hint: 'Cari produk atau kategori',
                onChanged: (v) => setState(() => _query = v),
              ),
            ),
          ],
        ),
      ),
      body: Column(
        children: [
          Container(
            height: 46,
            color: EcoColors.blueLight,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Row(
              children: [
                EcoFilterChip(
                  label: 'Terbanyak',
                  selected: _sort == _ProductSort.qty,
                  onTap: () => setState(() => _sort = _ProductSort.qty),
                ),
                const SizedBox(width: 8),
                EcoFilterChip(
                  label: 'Omzet',
                  selected: _sort == _ProductSort.revenue,
                  onTap: () => setState(() => _sort = _ProductSort.revenue),
                ),
                const SizedBox(width: 8),
                EcoFilterChip(
                  label: 'Laba',
                  selected: _sort == _ProductSort.profit,
                  onTap: () => setState(() => _sort = _ProductSort.profit),
                ),
              ],
            ),
          ),
          Expanded(
            child: filtered.isEmpty
                ? const EcoEmptyPlaceholder(
                    icon: Icons.inventory_2_outlined,
                    title: 'Tidak Ada Data',
                    message: 'Tidak ada produk terjual pada periode ini.',
                  )
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(14, 12, 14, 24),
                    itemCount: filtered.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (context, index) {
                      final p = filtered[index];
                      return Container(
                        padding: const EdgeInsets.all(13),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: const Color(0xFFEDEDED)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    '${index + 1}. ${p.name}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: ecoText(
                                      size: 14.5,
                                      weight: FontWeight.w700,
                                      color: EcoColors.textDark,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  '${formatQty(p.qty)} ${p.unit}',
                                  style: ecoText(
                                    size: 13,
                                    weight: FontWeight.w700,
                                    color: EcoColors.greenDeep,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '${p.category} · ${p.transactionCount} transaksi',
                              style: ecoText(
                                size: 12,
                                color: EcoColors.textSoft,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                Expanded(
                                  child: _MiniMetric(
                                    label: 'Omzet',
                                    value: formatRupiah(
                                      p.revenue,
                                      useDecimal: useDecimal,
                                    ),
                                    color: EcoColors.cyan,
                                  ),
                                ),
                                Expanded(
                                  child: _MiniMetric(
                                    label: 'Modal',
                                    value: formatRupiah(
                                      p.cost,
                                      useDecimal: useDecimal,
                                    ),
                                    color: EcoColors.text,
                                  ),
                                ),
                                Expanded(
                                  child: _MiniMetric(
                                    label: 'Laba',
                                    value: formatRupiah(
                                      p.profit,
                                      useDecimal: useDecimal,
                                    ),
                                    color: EcoColors.greenDeep,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

/// Drill-down seluruh kategori terlaku pada periode laporan.
class ReportTopCategoriesScreen extends StatelessWidget {
  const ReportTopCategoriesScreen({
    super.key,
    required this.subtitle,
    required this.categories,
  });

  final String subtitle;
  final List<CategorySalesRank> categories;

  @override
  Widget build(BuildContext context) {
    final state = EcoScope.of(context);
    final useDecimal = state.useDecimal;

    return EcoScaffold(
      header: EcoAppBar(
        title: 'Kategori Terlaku',
        subtitle: subtitle,
        leading: EcoIconButton(
          icon: Icons.arrow_back_rounded,
          tooltip: 'Kembali',
          onTap: () => Navigator.of(context).maybePop(),
        ),
      ),
      body: categories.isEmpty
          ? const EcoEmptyPlaceholder(
              icon: Icons.category_outlined,
              title: 'Tidak Ada Data',
              message: 'Tidak ada kategori terjual pada periode ini.',
            )
          : ListView.separated(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 24),
              itemCount: categories.length,
              separatorBuilder: (_, _) => const SizedBox(height: 8),
              itemBuilder: (context, index) {
                final cat = categories[index];
                final color = state.colorForCategory(cat.category);
                return Container(
                  padding: const EdgeInsets.all(13),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFFEDEDED)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 11,
                            height: 11,
                            decoration: BoxDecoration(
                              color: color,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              cat.category,
                              style: ecoText(
                                size: 14.5,
                                weight: FontWeight.w700,
                                color: EcoColors.textDark,
                              ),
                            ),
                          ),
                          Text(
                            '${cat.sharePercent.round()}%',
                            style: ecoText(
                              size: 13.5,
                              weight: FontWeight.w700,
                              color: EcoColors.text,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: LinearProgressIndicator(
                          value: (cat.sharePercent / 100).clamp(0.0, 1.0),
                          minHeight: 6,
                          backgroundColor: EcoColors.blueLight,
                          valueColor: AlwaysStoppedAnimation<Color>(color),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        '${formatQty(cat.qty)} terjual · ${cat.productCount} produk',
                        style: ecoText(size: 12, color: EcoColors.textSoft),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(
                            child: _MiniMetric(
                              label: 'Omzet',
                              value: formatRupiah(
                                cat.revenue,
                                useDecimal: useDecimal,
                              ),
                              color: EcoColors.cyan,
                            ),
                          ),
                          Expanded(
                            child: _MiniMetric(
                              label: 'Modal',
                              value: formatRupiah(
                                cat.cost,
                                useDecimal: useDecimal,
                              ),
                              color: EcoColors.text,
                            ),
                          ),
                          Expanded(
                            child: _MiniMetric(
                              label: 'Laba',
                              value: formatRupiah(
                                cat.profit,
                                useDecimal: useDecimal,
                              ),
                              color: EcoColors.greenDeep,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                );
              },
            ),
    );
  }
}

class _MiniMetric extends StatelessWidget {
  const _MiniMetric({
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: ecoText(size: 11, color: EcoColors.textSoft)),
        const SizedBox(height: 1),
        Text(
          value,
          style: ecoText(size: 12.5, weight: FontWeight.w700, color: color),
        ),
      ],
    );
  }
}
