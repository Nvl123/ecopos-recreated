import 'package:drift/drift.dart';

import '../../models.dart';
import '../local/app_database.dart';
import 'repository_helpers.dart';

class TransactionRepository {
  TransactionRepository(this.db);

  final AppDatabase db;

  TransactionRecord _toDomain(
    TransactionRow row,
    List<TransactionItemRow> itemRows, {
    bool countTaxAsIncome = false,
  }) {
    final items = itemRows.map((i) {
      final hasVariant = i.variantId != null && i.variantId!.isNotEmpty;
      final variant = hasVariant
          ? ProductVariant(
              id: i.variantId!,
              name: i.productName,
              sku: i.sku ?? '',
              price: i.unitPrice.round(),
              costPrice: i.costPrice.round(),
              unit: i.unit,
            )
          : null;
      return CartItem(
        product: Product(
          id: i.productId ?? i.id,
          name: i.productName,
          sku: i.sku ?? '',
          category: i.categoryName,
          price: i.unitPrice.round(),
          unit: i.unit,
          costPrice: i.costPrice.round(),
          hasVariants: hasVariant,
        ),
        variant: variant,
        qty: i.qty,
      );
    }).toList();

    final taxAmt = row.taxAmount.round();
    final expectedInclusive =
        row.subtotal - row.discountAmount + row.shippingFee + row.serviceFee;
    final expectedExclusive = expectedInclusive + row.taxAmount;
    final inferredTaxInclusive = taxAmt > 0 &&
        (row.total - expectedInclusive).abs() <
            (row.total - expectedExclusive).abs();

    return TransactionRecord(
      id: row.id,
      invoice: row.invoice,
      items: items,
      paid: row.paid.round(),
      method: row.paymentMethod,
      createdAt: DateTime.fromMillisecondsSinceEpoch(row.createdAt),
      note: row.note,
      customer: row.customerName,
      printNote: row.printNote,
      status: row.status,
      type: row.type,
      subtotalAmount: row.subtotal.round(),
      discountAmount: row.discountAmount.round(),
      shippingFee: row.shippingFee.round(),
      serviceFee: row.serviceFee.round(),
      taxAmount: taxAmt,
      taxInclusive: inferredTaxInclusive,
      countTaxAsIncome: countTaxAsIncome,
      totalCostAmount: row.totalCost.round(),
      totalAmount: row.total.round(),
      queueNumber: row.queueNumber,
    );
  }

  Future<List<TransactionRecord>> getAll({
    DateTime? from,
    DateTime? to,
    String? query,
    bool includeCancelled = true,
    String? type,
    bool countTaxAsIncome = false,
  }) async {
    final stmt = db.select(db.transactions)..where((t) => t.deletedAt.isNull());

    if (from != null) {
      final startMs = DateTime(
        from.year,
        from.month,
        from.day,
      ).millisecondsSinceEpoch;
      stmt.where((t) => t.createdAt.isBiggerOrEqualValue(startMs));
    }
    if (to != null) {
      final endMs = DateTime(
        to.year,
        to.month,
        to.day,
        23,
        59,
        59,
        999,
      ).millisecondsSinceEpoch;
      stmt.where((t) => t.createdAt.isSmallerOrEqualValue(endMs));
    }
    if (!includeCancelled) {
      stmt.where((t) => t.status.equals('DIBATALKAN').not());
    }
    if (type != null && type.isNotEmpty) {
      stmt.where((t) => t.type.equals(type));
    }

    stmt.orderBy([(t) => OrderingTerm.desc(t.createdAt)]);
    final rows = await stmt.get();
    if (rows.isEmpty) return [];

    final ids = rows.map((r) => r.id).toList();
    final itemRows = await (db.select(
      db.transactionItems,
    )..where((t) => t.transactionId.isIn(ids))).get();
    final itemsByTrx = <String, List<TransactionItemRow>>{};
    for (final item in itemRows) {
      itemsByTrx.putIfAbsent(item.transactionId, () => []).add(item);
    }

    var records = rows
        .map(
          (r) => _toDomain(
            r,
            itemsByTrx[r.id] ?? const [],
            countTaxAsIncome: countTaxAsIncome,
          ),
        )
        .toList();

    final q = query?.trim().toLowerCase() ?? '';
    if (q.isNotEmpty) {
      records = records.where((trx) {
        final haystack = [
          trx.invoice,
          trx.note,
          trx.method,
          trx.customer,
          ...trx.items.map(
            (i) => '${i.product.name} ${i.product.sku} ${i.product.category}',
          ),
        ].join(' ').toLowerCase();
        return haystack.contains(q);
      }).toList();
    }

    return records;
  }

  Future<TransactionRecord?> getById(
    String id, {
    bool countTaxAsIncome = false,
  }) async {
    final row = await (db.select(
      db.transactions,
    )..where((t) => t.id.equals(id) & t.deletedAt.isNull())).getSingleOrNull();
    if (row == null) return null;
    final items = await (db.select(
      db.transactionItems,
    )..where((t) => t.transactionId.equals(id))).get();
    return _toDomain(row, items, countTaxAsIncome: countTaxAsIncome);
  }

  Future<void> create(
    TransactionRecord record, {
    String? type,
    int? subtotal,
    int? discountAmount,
    int? shippingFee,
    int? serviceFee,
    int? taxAmount,
    int? total,
    bool? taxInclusive,
    int? totalCost,
    int? queueNumber,
    String? customerId,
    Map<String, int>? itemDiscounts,
    bool adjustStock = false,
    bool recordOutbox = true,
  }) async {
    final createdMs = record.createdAt.millisecondsSinceEpoch;
    final ts = nowMs();
    final resolvedType = type ?? record.type;
    final resolvedSubtotal = subtotal ?? record.subtotal;
    final resolvedDiscount = discountAmount ?? record.discountAmount;
    final resolvedShipping = shippingFee ?? record.shippingFee;
    final resolvedService = serviceFee ?? record.serviceFee;
    final resolvedTax = taxAmount ?? record.taxAmount;
    final resolvedTaxInclusive = taxInclusive ?? record.taxInclusive;
    final computedTotal =
        total ??
        (record.items.isEmpty ? record.totalAmount : null) ??
        (resolvedSubtotal -
            resolvedDiscount +
            resolvedShipping +
            resolvedService +
            (resolvedTaxInclusive ? 0 : resolvedTax));
    final computedCost =
        totalCost ??
        record.totalCostAmount ??
        record.items.fold<int>(0, (sum, item) => sum + item.totalCost);
    final change = record.paid > computedTotal
        ? record.paid - computedTotal
        : 0;
    final resolvedStatus = record.status == 'DIBATALKAN'
        ? 'DIBATALKAN'
        : (record.paid >= computedTotal ? 'LUNAS' : 'BELUM LUNAS');

    await db.transaction(() async {
      await db
          .into(db.transactions)
          .insert(
            TransactionsCompanion.insert(
              id: record.id,
              invoice: record.invoice,
              type: Value(resolvedType),
              status: Value(resolvedStatus),
              subtotal: Value(resolvedSubtotal.toDouble()),
              discountAmount: Value(resolvedDiscount.toDouble()),
              shippingFee: Value(resolvedShipping.toDouble()),
              serviceFee: Value(resolvedService.toDouble()),
              taxAmount: Value(resolvedTax.toDouble()),
              total: Value(computedTotal.toDouble()),
              totalCost: Value(computedCost.toDouble()),
              paid: Value(record.paid.toDouble()),
              changeAmount: Value(change.toDouble()),
              paymentMethod: Value(record.method),
              customerId: Value(customerId),
              customerName: Value(record.customer),
              note: Value(record.note),
              printNote: Value(record.printNote),
              queueNumber: Value(queueNumber ?? record.queueNumber),
              createdAt: createdMs,
              updatedAt: ts,
            ),
          );

      final remainingDiscounts = <String, int>{...?itemDiscounts};
      for (final item in record.items) {
        final itemId = newId();
        final prodRow = await (db.select(
          db.products,
        )..where((t) => t.id.equals(item.product.id))).getSingleOrNull();
        final availableDiscount = remainingDiscounts[item.product.id] ?? 0;
        final itemDiscount = availableDiscount.clamp(0, item.subtotal);
        if (itemDiscount > 0) {
          remainingDiscounts[item.product.id] =
              availableDiscount - itemDiscount;
        }
        final netItemSubtotal = item.subtotal - itemDiscount;

        await db
            .into(db.transactionItems)
            .insert(
              TransactionItemsCompanion.insert(
                id: itemId,
                transactionId: record.id,
                productId: Value(prodRow?.id),
                variantId: Value(item.variant?.id),
                productName: item.displayName,
                categoryName: Value(item.product.category),
                sku: Value(
                  (item.variant?.sku.isNotEmpty == true
                          ? item.variant!.sku
                          : item.product.sku)
                      .isEmpty
                      ? null
                      : (item.variant?.sku.isNotEmpty == true
                            ? item.variant!.sku
                            : item.product.sku),
                ),
                unit: Value(item.unitName),
                unitPrice: Value(item.unitPrice.toDouble()),
                costPrice: Value(item.unitCostPrice.toDouble()),
                qty: Value(item.qty),
                discountAmount: Value(itemDiscount.toDouble()),
                subtotal: Value(netItemSubtotal.toDouble()),
              ),
            );

        if (adjustStock && prodRow != null) {
          final vId = item.variant?.id;
          if (vId != null) {
            final vRow = await (db.select(
              db.productVariants,
            )..where((t) => t.id.equals(vId))).getSingleOrNull();
            if (vRow != null && !vRow.unlimited) {
              final delta = -item.qty;
              await (db.update(
                db.productVariants,
              )..where((t) => t.id.equals(vId))).write(
                ProductVariantsCompanion(
                  stock: Value(vRow.stock + delta),
                  updatedAt: Value(ts),
                ),
              );
              final smId = newId();
              await db
                  .into(db.stockMovements)
                  .insert(
                    StockMovementsCompanion.insert(
                      id: smId,
                      productId: prodRow.id,
                      variantId: Value(vId),
                      delta: delta,
                      reason: 'SALE',
                      refId: Value(record.id),
                      createdAt: ts,
                    ),
                  );
              if (recordOutbox) {
                await recordSyncOutbox(
                  db,
                  entityType: 'stock_movements',
                  entityId: smId,
                  operation: 'INSERT',
                  payload: {
                    'id': smId,
                    'product_id': prodRow.id,
                    'variant_id': vId,
                    'delta': delta,
                    'reason': 'SALE',
                    'ref_id': record.id,
                    'created_at': ts,
                  },
                );
              }
            }
          } else if (!prodRow.unlimited) {
            final delta = -item.qty;
            await (db.update(
              db.products,
            )..where((t) => t.id.equals(prodRow.id))).write(
              ProductsCompanion(
                stock: Value(prodRow.stock + delta),
                updatedAt: Value(ts),
              ),
            );
            final smId = newId();
            await db
                .into(db.stockMovements)
                .insert(
                  StockMovementsCompanion.insert(
                    id: smId,
                    productId: prodRow.id,
                    delta: delta,
                    reason: 'SALE',
                    refId: Value(record.id),
                    createdAt: ts,
                  ),
                );
            if (recordOutbox) {
              await recordSyncOutbox(
                db,
                entityType: 'stock_movements',
                entityId: smId,
                operation: 'INSERT',
                payload: {
                  'id': smId,
                  'product_id': prodRow.id,
                  'delta': delta,
                  'reason': 'SALE',
                  'ref_id': record.id,
                  'created_at': ts,
                },
              );
            }
          }
        }
      }

      if (record.paid > 0) {
        await db
            .into(db.transactionPayments)
            .insert(
              TransactionPaymentsCompanion.insert(
                id: newId(),
                transactionId: record.id,
                amount: record.paid.toDouble(),
                method: record.method,
                note: const Value('Pembayaran awal'),
                paidAt: createdMs,
              ),
            );
      }

      if (recordOutbox) {
        await recordSyncOutbox(
          db,
          entityType: 'transactions',
          entityId: record.id,
          operation: 'INSERT',
          payload: {
            'id': record.id,
            'invoice': record.invoice,
            'type': resolvedType,
            'status': resolvedStatus,
            'total': computedTotal,
            'paid': record.paid,
            'created_at': createdMs,
          },
        );
      }
    });
  }

  Future<void> cancel(
    String id, {
    bool restock = false,
    String? autoNote,
    bool recordOutbox = true,
  }) async {
    final ts = nowMs();
    await db.transaction(() async {
      final trx =
          await (db.select(db.transactions)
                ..where((t) => t.id.equals(id) & t.deletedAt.isNull()))
              .getSingleOrNull();
      if (trx == null || trx.status == 'DIBATALKAN') return;

      final nextNote = (autoNote != null && trx.note.trim().isEmpty)
          ? autoNote
          : trx.note;

      await (db.update(db.transactions)..where((t) => t.id.equals(id))).write(
        TransactionsCompanion(
          status: const Value('DIBATALKAN'),
          note: Value(nextNote),
          updatedAt: Value(ts),
        ),
      );

      if (restock) {
        final items = await (db.select(
          db.transactionItems,
        )..where((t) => t.transactionId.equals(id))).get();
        for (final item in items) {
          final pid = item.productId;
          if (pid == null) continue;
          final vId = item.variantId;
          if (vId != null && vId.isNotEmpty) {
            final vRow = await (db.select(
              db.productVariants,
            )..where((t) => t.id.equals(vId))).getSingleOrNull();
            if (vRow == null || vRow.unlimited) continue;
            final delta = item.qty;
            await (db.update(
              db.productVariants,
            )..where((t) => t.id.equals(vId))).write(
              ProductVariantsCompanion(
                stock: Value(vRow.stock + delta),
                updatedAt: Value(ts),
              ),
            );
            final smId = newId();
            await db
                .into(db.stockMovements)
                .insert(
                  StockMovementsCompanion.insert(
                    id: smId,
                    productId: pid,
                    variantId: Value(vId),
                    delta: delta,
                    reason: 'CANCEL_RESTOCK',
                    refId: Value(id),
                    createdAt: ts,
                  ),
                );
            if (recordOutbox) {
              await recordSyncOutbox(
                db,
                entityType: 'stock_movements',
                entityId: smId,
                operation: 'INSERT',
                payload: {
                  'id': smId,
                  'product_id': pid,
                  'variant_id': vId,
                  'delta': delta,
                  'reason': 'CANCEL_RESTOCK',
                  'ref_id': id,
                  'created_at': ts,
                },
              );
            }
            continue;
          }

          final prodRow = await (db.select(
            db.products,
          )..where((t) => t.id.equals(pid))).getSingleOrNull();
          if (prodRow == null || prodRow.unlimited) continue;

          final delta = item.qty;
          await (db.update(db.products)..where((t) => t.id.equals(pid))).write(
            ProductsCompanion(
              stock: Value(prodRow.stock + delta),
              updatedAt: Value(ts),
            ),
          );
          final smId = newId();
          await db
              .into(db.stockMovements)
              .insert(
                StockMovementsCompanion.insert(
                  id: smId,
                  productId: pid,
                  delta: delta,
                  reason: 'CANCEL_RESTOCK',
                  refId: Value(id),
                  createdAt: ts,
                ),
              );
          if (recordOutbox) {
            await recordSyncOutbox(
              db,
              entityType: 'stock_movements',
              entityId: smId,
              operation: 'INSERT',
              payload: {
                'id': smId,
                'product_id': pid,
                'delta': delta,
                'reason': 'CANCEL_RESTOCK',
                'ref_id': id,
                'created_at': ts,
              },
            );
          }
        }
      }

      if (recordOutbox) {
        await recordSyncOutbox(
          db,
          entityType: 'transactions',
          entityId: id,
          operation: 'CANCEL',
          payload: {'id': id, 'status': 'DIBATALKAN', 'updated_at': ts},
        );
      }
    });
  }

  Future<void> updateNote(
    String id,
    String note, {
    bool recordOutbox = true,
  }) async {
    final ts = nowMs();
    await db.transaction(() async {
      await (db.update(db.transactions)..where((t) => t.id.equals(id))).write(
        TransactionsCompanion(note: Value(note), updatedAt: Value(ts)),
      );
      if (recordOutbox) {
        await recordSyncOutbox(
          db,
          entityType: 'transactions',
          entityId: id,
          operation: 'UPDATE_NOTE',
          payload: {'id': id, 'note': note, 'updated_at': ts},
        );
      }
    });
  }

  Future<void> addPayment({
    required String transactionId,
    required int amount,
    required String method,
    String note = '',
    bool recordOutbox = true,
  }) async {
    final ts = nowMs();
    await db.transaction(() async {
      final trx = await (db.select(
        db.transactions,
      )..where((t) => t.id.equals(transactionId))).getSingleOrNull();
      if (trx == null) return;

      final paymentId = newId();
      await db
          .into(db.transactionPayments)
          .insert(
            TransactionPaymentsCompanion.insert(
              id: paymentId,
              transactionId: transactionId,
              amount: amount.toDouble(),
              method: method,
              note: Value(note),
              paidAt: ts,
            ),
          );

      final payments = await (db.select(
        db.transactionPayments,
      )..where((t) => t.transactionId.equals(transactionId))).get();
      final totalPaid = payments.fold<double>(0, (sum, p) => sum + p.amount);
      final change = totalPaid > trx.total ? totalPaid - trx.total : 0.0;
      final nextStatus = trx.status == 'DIBATALKAN'
          ? 'DIBATALKAN'
          : (totalPaid >= trx.total ? 'LUNAS' : 'BELUM LUNAS');

      await (db.update(
        db.transactions,
      )..where((t) => t.id.equals(transactionId))).write(
        TransactionsCompanion(
          paid: Value(totalPaid),
          changeAmount: Value(change),
          status: Value(nextStatus),
          updatedAt: Value(ts),
        ),
      );

      if (recordOutbox) {
        await recordSyncOutbox(
          db,
          entityType: 'transaction_payments',
          entityId: paymentId,
          operation: 'INSERT',
          payload: {
            'id': paymentId,
            'transaction_id': transactionId,
            'amount': amount,
            'method': method,
            'note': note,
            'paid_at': ts,
          },
        );
      }
    });
  }

  Future<List<TransactionPaymentRow>> getPayments(String transactionId) {
    return (db.select(db.transactionPayments)
          ..where((t) => t.transactionId.equals(transactionId))
          ..orderBy([(t) => OrderingTerm.asc(t.paidAt)]))
        .get();
  }

  Future<List<TransactionPaymentRow>> getAllPayments() {
    return (db.select(db.transactionPayments)
          ..orderBy([
            (t) => OrderingTerm.asc(t.paidAt),
            (t) => OrderingTerm.asc(t.id),
          ]))
        .get();
  }
}
