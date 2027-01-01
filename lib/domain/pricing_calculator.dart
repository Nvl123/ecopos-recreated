import '../models.dart';

/// Input parameters for computing checkout totals, fees, taxes, and profit.
class PricingInput {
  const PricingInput({
    required this.items,
    this.discount,
    this.shippingFee = 0,
    this.serviceFeePercent = 0,
    this.taxPercent = 0,
    this.includeShippingInTax = false,
    this.includeServiceInTax = true,
    this.taxInclusive = false,
    this.countTaxAsIncome = false,
  });

  final List<CartItem> items;
  final DiscountItem? discount;
  final int shippingFee;
  final int serviceFeePercent;
  final int taxPercent;
  final bool includeShippingInTax;
  final bool includeServiceInTax;
  final bool taxInclusive;
  final bool countTaxAsIncome;
}

/// Per-line pricing snapshot after item-level discount allocation.
class PricedLineItem {
  const PricedLineItem({
    required this.item,
    required this.grossSubtotal,
    required this.discountAmount,
    required this.netSubtotal,
    required this.totalCost,
    required this.grossProfit,
  });

  final CartItem item;
  final int grossSubtotal;
  final int discountAmount;
  final int netSubtotal;
  final int totalCost;
  final int grossProfit;
}

/// Full checkout calculation result.
class PricingBreakdown {
  const PricingBreakdown({
    required this.lineItems,
    required this.subtotal,
    required this.discountAmount,
    required this.discountedSubtotal,
    required this.shippingFee,
    required this.serviceFeePercent,
    required this.serviceFee,
    required this.taxableBase,
    required this.taxPercent,
    required this.taxInclusive,
    required this.countTaxAsIncome,
    required this.taxAmount,
    required this.grandTotal,
    required this.netRevenue,
    required this.totalCost,
    required this.netProfit,
  });

  final List<PricedLineItem> lineItems;
  final int subtotal;
  final int discountAmount;
  final int discountedSubtotal;
  final int shippingFee;
  final int serviceFeePercent;
  final int serviceFee;
  final int taxableBase;
  final int taxPercent;
  final bool taxInclusive;
  final bool countTaxAsIncome;
  final int taxAmount;
  final int grandTotal;
  final int netRevenue;
  final int totalCost;
  final int netProfit;

  bool get hasAdjustments =>
      discountAmount > 0 ||
      shippingFee > 0 ||
      serviceFee > 0 ||
      taxAmount > 0;

  /// Per-product discount map (aggregated by product ID) for persistence.
  Map<String, int> get itemDiscounts {
    final map = <String, int>{};
    for (final line in lineItems) {
      if (line.discountAmount <= 0) continue;
      map.update(
        line.item.product.id,
        (value) => value + line.discountAmount,
        ifAbsent: () => line.discountAmount,
      );
    }
    return map;
  }
}

/// Pure POS pricing engine for discounts, shipping, service fee, tax
/// (exclusive/inclusive), cost of goods sold, and net profit.
class PricingCalculator {
  const PricingCalculator._();

  static PricingBreakdown calculate(PricingInput input) {
    final grossList = <int>[];
    final costList = <int>[];
    final eligibleIndices = <int>[];
    final discount = input.discount;
    final restrictedIds =
        (discount != null && discount.restrictToProducts)
            ? discount.productIds.toSet()
            : null;

    var subtotal = 0;
    var totalCost = 0;
    var eligibleSubtotal = 0;

    for (var i = 0; i < input.items.length; i++) {
      final item = input.items[i];
      final gross = item.product.price * item.qty;
      final cost = item.product.costPrice * item.qty;
      grossList.add(gross);
      costList.add(cost);
      subtotal += gross;
      totalCost += cost;

      if (discount != null && discount.value > 0) {
        final isEligible =
            restrictedIds == null || restrictedIds.contains(item.product.id);
        if (isEligible && gross > 0) {
          eligibleIndices.add(i);
          eligibleSubtotal += gross;
        }
      }
    }

    final discounts = List<int>.filled(input.items.length, 0);
    if (discount != null && discount.value > 0 && eligibleIndices.isNotEmpty) {
      if (discount.isPercent) {
        final pct = discount.value.clamp(0, 100);
        for (final idx in eligibleIndices) {
          final gross = grossList[idx];
          discounts[idx] = (gross * pct / 100).round().clamp(0, gross);
        }
      } else if (eligibleSubtotal > 0) {
        final totalFixed = discount.value.clamp(0, eligibleSubtotal);
        var allocated = 0;
        for (var pos = 0; pos < eligibleIndices.length; pos++) {
          final idx = eligibleIndices[pos];
          final gross = grossList[idx];
          if (pos == eligibleIndices.length - 1) {
            discounts[idx] = (totalFixed - allocated).clamp(0, gross);
          } else {
            final share = (totalFixed * gross / eligibleSubtotal)
                .round()
                .clamp(0, gross);
            final remaining = totalFixed - allocated;
            final clamped = share > remaining ? remaining : share;
            discounts[idx] = clamped;
            allocated += clamped;
          }
        }
      }
    }

    final lineItems = <PricedLineItem>[];
    var discountAmount = 0;
    for (var i = 0; i < input.items.length; i++) {
      final itemDiscount = discounts[i];
      final netSubtotal = grossList[i] - itemDiscount;
      final cost = costList[i];
      discountAmount += itemDiscount;
      lineItems.add(
        PricedLineItem(
          item: input.items[i],
          grossSubtotal: grossList[i],
          discountAmount: itemDiscount,
          netSubtotal: netSubtotal,
          totalCost: cost,
          grossProfit: netSubtotal - cost,
        ),
      );
    }

    final discountedSubtotal = subtotal - discountAmount;
    final shipping = input.shippingFee < 0 ? 0 : input.shippingFee;
    final servicePct = input.serviceFeePercent.clamp(0, 100);
    final serviceFee = servicePct == 0
        ? 0
        : (discountedSubtotal * servicePct / 100).round();

    final taxPct = input.taxPercent.clamp(0, 100);
    final taxableBase = discountedSubtotal +
        (input.includeShippingInTax ? shipping : 0) +
        (input.includeServiceInTax ? serviceFee : 0);

    final int taxAmount;
    if (taxPct == 0 || taxableBase <= 0) {
      taxAmount = 0;
    } else if (input.taxInclusive) {
      taxAmount = (taxableBase * taxPct / (100 + taxPct)).round();
    } else {
      taxAmount = (taxableBase * taxPct / 100).round();
    }

    final preTaxTotal = discountedSubtotal + shipping + serviceFee;
    final grandTotal =
        input.taxInclusive ? preTaxTotal : (preTaxTotal + taxAmount);
    final netRevenue =
        input.countTaxAsIncome ? grandTotal : (grandTotal - taxAmount);
    final netProfit = netRevenue - totalCost;

    return PricingBreakdown(
      lineItems: List<PricedLineItem>.unmodifiable(lineItems),
      subtotal: subtotal,
      discountAmount: discountAmount,
      discountedSubtotal: discountedSubtotal,
      shippingFee: shipping,
      serviceFeePercent: servicePct,
      serviceFee: serviceFee,
      taxableBase: taxableBase,
      taxPercent: taxPct,
      taxInclusive: input.taxInclusive,
      countTaxAsIncome: input.countTaxAsIncome,
      taxAmount: taxAmount,
      grandTotal: grandTotal,
      netRevenue: netRevenue,
      totalCost: totalCost,
      netProfit: netProfit,
    );
  }
}
