import '../models.dart';
import '../utils/format.dart';

enum ReportPeriod { today, lastWeek, thisMonth, custom }

/// Resolved inclusive day range for a report query.
class ReportRange {
  const ReportRange({
    required this.start,
    required this.end,
    required this.title,
  });

  final DateTime start;
  final DateTime end;
  final String title;

  String get subtitle => formatTanggalRange(start, end);
}

/// Aggregated sales metrics for one product (or variant line) inside a range.
class ProductSalesRank {
  const ProductSalesRank({
    required this.productId,
    required this.name,
    required this.category,
    required this.unit,
    required this.qty,
    required this.revenue,
    required this.cost,
    required this.transactionCount,
  });

  final String productId;
  final String name;
  final String category;
  final String unit;
  final double qty;
  final int revenue;
  final int cost;
  final int transactionCount;

  int get profit => revenue - cost;
}

/// Aggregated sales metrics for one product category inside a range.
class CategorySalesRank {
  const CategorySalesRank({
    required this.category,
    required this.qty,
    required this.revenue,
    required this.cost,
    required this.productCount,
    required this.sharePercent,
  });

  final String category;
  final double qty;
  final int revenue;
  final int cost;
  final int productCount;
  final double sharePercent;

  int get profit => revenue - cost;
}

/// Full report summary computed from persisted transactions.
class ReportSummary {
  const ReportSummary({
    required this.range,
    required this.transactions,
    required this.transactionCount,
    required this.unsettledCount,
    required this.unsettledAmount,
    required this.revenue,
    required this.expense,
    required this.totalCost,
    required this.profit,
    required this.topProducts,
    required this.topCategories,
  });

  final ReportRange range;
  final List<TransactionRecord> transactions;
  final int transactionCount;
  final int unsettledCount;
  final int unsettledAmount;
  final int revenue;
  final int expense;
  final int totalCost;
  final int profit;
  final List<ProductSalesRank> topProducts;
  final List<CategorySalesRank> topCategories;

  List<TransactionRecord> get incomeTransactions =>
      transactions.where((t) => t.isIncome).toList(growable: false);

  List<TransactionRecord> get expenseTransactions =>
      transactions.where((t) => t.isExpense).toList(growable: false);

  List<TransactionRecord> get unsettledTransactions => transactions
      .where((t) => t.isIncome && t.isUnpaid)
      .toList(growable: false);
}

class _ProductBucket {
  _ProductBucket({
    required this.productId,
    required this.name,
    required this.category,
    required this.unit,
  });

  final String productId;
  final String name;
  final String category;
  final String unit;
  double qty = 0;
  int revenue = 0;
  int cost = 0;
  final Set<String> trxIds = {};
}

class _CategoryBucket {
  _CategoryBucket(this.category);

  final String category;
  double qty = 0;
  int revenue = 0;
  int cost = 0;
  final Set<String> productIds = {};
}

/// Pure POS report aggregation engine.
class ReportCalculator {
  const ReportCalculator._();

  static String titleFor(ReportPeriod period) {
    switch (period) {
      case ReportPeriod.today:
        return 'Hari Ini';
      case ReportPeriod.lastWeek:
        return 'Minggu Lalu';
      case ReportPeriod.thisMonth:
        return 'Bulan Ini';
      case ReportPeriod.custom:
        return 'Atur Rentang';
    }
  }

  static ReportRange resolveRange({
    required ReportPeriod period,
    required DateTime now,
    DateTime? customStart,
    DateTime? customEnd,
  }) {
    final today = DateTime(now.year, now.month, now.day);
    switch (period) {
      case ReportPeriod.today:
        return ReportRange(
          start: today,
          end: today,
          title: titleFor(period),
        );
      case ReportPeriod.lastWeek:
        final thisWeek = startOfWeek(now);
        return ReportRange(
          start: DateTime(thisWeek.year, thisWeek.month, thisWeek.day - 7),
          end: DateTime(thisWeek.year, thisWeek.month, thisWeek.day - 1),
          title: titleFor(period),
        );
      case ReportPeriod.thisMonth:
        return ReportRange(
          start: DateTime(now.year, now.month, 1),
          end: DateTime(now.year, now.month + 1, 0),
          title: titleFor(period),
        );
      case ReportPeriod.custom:
        final rawStart = customStart == null
            ? today
            : DateTime(customStart.year, customStart.month, customStart.day);
        final rawEnd = customEnd == null
            ? today
            : DateTime(customEnd.year, customEnd.month, customEnd.day);
        if (rawEnd.isBefore(rawStart)) {
          return ReportRange(
            start: rawEnd,
            end: rawStart,
            title: titleFor(period),
          );
        }
        return ReportRange(
          start: rawStart,
          end: rawEnd,
          title: titleFor(period),
        );
    }
  }

  static ReportSummary compute({
    required Iterable<TransactionRecord> transactions,
    required ReportRange range,
  }) {
    final filtered = transactions
        .where(
          (trx) =>
              !trx.isCancelled &&
              isWithinDays(trx.createdAt, range.start, range.end),
        )
        .toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));

    var revenue = 0;
    var expense = 0;
    var totalCost = 0;
    var unsettledCount = 0;
    var unsettledAmount = 0;

    final productBuckets = <String, _ProductBucket>{};
    final categoryBuckets = <String, _CategoryBucket>{};

    for (final trx in filtered) {
      if (trx.isExpense) {
        expense += trx.total;
        continue;
      }

      revenue += trx.revenue;
      totalCost += trx.cost;
      if (trx.isUnpaid) {
        unsettledCount++;
        unsettledAmount += trx.remaining;
      }

      for (final item in trx.items) {
        final key = item.lineKey;
        final productBucket = productBuckets.putIfAbsent(
          key,
          () => _ProductBucket(
            productId: item.product.id,
            name: item.displayName,
            category: item.product.category,
            unit: item.unitName,
          ),
        );
        productBucket
          ..qty += item.qty
          ..revenue += item.subtotal
          ..cost += item.totalCost
          ..trxIds.add(trx.id);

        final catName = item.product.category.trim().isEmpty
            ? 'Tanpa Kategori'
            : item.product.category;
        final categoryBucket = categoryBuckets.putIfAbsent(
          catName,
          () => _CategoryBucket(catName),
        );
        categoryBucket
          ..qty += item.qty
          ..revenue += item.subtotal
          ..cost += item.totalCost
          ..productIds.add(key);
      }
    }

    final topProducts = productBuckets.values
        .map(
          (b) => ProductSalesRank(
            productId: b.productId,
            name: b.name,
            category: b.category,
            unit: b.unit,
            qty: b.qty,
            revenue: b.revenue,
            cost: b.cost,
            transactionCount: b.trxIds.length,
          ),
        )
        .toList()
      ..sort((a, b) {
        final byQty = b.qty.compareTo(a.qty);
        if (byQty != 0) return byQty;
        return b.revenue.compareTo(a.revenue);
      });

    final totalCatRevenue =
        categoryBuckets.values.fold<int>(0, (sum, b) => sum + b.revenue);
    final topCategories = categoryBuckets.values
        .map(
          (b) => CategorySalesRank(
            category: b.category,
            qty: b.qty,
            revenue: b.revenue,
            cost: b.cost,
            productCount: b.productIds.length,
            sharePercent: totalCatRevenue == 0
                ? 0
                : (b.revenue * 100 / totalCatRevenue),
          ),
        )
        .toList()
      ..sort((a, b) {
        final byRev = b.revenue.compareTo(a.revenue);
        if (byRev != 0) return byRev;
        return b.qty.compareTo(a.qty);
      });

    return ReportSummary(
      range: range,
      transactions: List<TransactionRecord>.unmodifiable(filtered),
      transactionCount: filtered.length,
      unsettledCount: unsettledCount,
      unsettledAmount: unsettledAmount,
      revenue: revenue,
      expense: expense,
      totalCost: totalCost,
      profit: revenue - totalCost - expense,
      topProducts: List<ProductSalesRank>.unmodifiable(topProducts),
      topCategories: List<CategorySalesRank>.unmodifiable(topCategories),
    );
  }
}
