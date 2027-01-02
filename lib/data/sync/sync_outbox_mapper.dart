import 'dart:convert';

import 'package:drift/drift.dart';

import '../local/app_database.dart';
import 'sync_models.dart';

/// Settings keys that belong strictly to the local device and must never be
/// pushed to or overwritten by Cloudflare D1.
bool isLocalOnlySettingKey(String key) {
  return key == 'db_initialized_v1' || key.startsWith('__sync_');
}

/// Expansion of one `sync_outbox` row into one or more parent-before-child
/// push operations (for example `products` + its variants/wholesales/options,
/// or `transactions` + its items/payments).
class OutboxExpansion {
  const OutboxExpansion({
    required this.outboxRow,
    required this.ops,
  });

  final SyncOutboxRow outboxRow;
  final List<SyncPushOp> ops;
}

class SyncOutboxMapper {
  const SyncOutboxMapper._();

  static int _entityPushPriority(String entityType) {
    switch (entityType) {
      case 'app_settings':
      case 'categories':
      case 'units':
      case 'payment_methods':
        return 0;
      case 'products':
      case 'customers':
      case 'discounts':
        return 1;
      case 'product_variants':
      case 'product_wholesales':
      case 'product_options':
      case 'discount_products':
        return 2;
      case 'transactions':
        return 3;
      case 'transaction_items':
      case 'transaction_payments':
      case 'stock_movements':
        return 4;
      default:
        return 5;
    }
  }

  static Future<List<SyncOutboxRow>> getPendingRows(
    AppDatabase db, {
    int limit = 200,
  }) async {
    final rows = await (db.select(db.syncOutbox)
          ..where((t) => t.status.equals('PENDING'))
          ..orderBy([
            (t) => OrderingTerm.asc(t.createdAt),
            (t) => OrderingTerm.asc(t.id),
          ])
          ..limit(limit))
        .get();
    rows.sort((a, b) {
      final byTime = a.createdAt.compareTo(b.createdAt);
      if (byTime != 0) return byTime;
      final byPriority =
          _entityPushPriority(a.entityType).compareTo(
            _entityPushPriority(b.entityType),
          );
      if (byPriority != 0) return byPriority;
      return a.id.compareTo(b.id);
    });
    return rows;
  }

  static Future<int> countPending(AppDatabase db) async {
    final expr = db.syncOutbox.id.count();
    final query = db.selectOnly(db.syncOutbox)
      ..addColumns([expr])
      ..where(db.syncOutbox.status.equals('PENDING'));
    final row = await query.getSingle();
    return row.read(expr) ?? 0;
  }

  static Future<OutboxExpansion> expandOutboxRow(
    AppDatabase db,
    SyncOutboxRow row, {
    required String deviceId,
  }) async {
    final fallbackPayload = _decodePayload(row.payloadJson);
    final op = row.operation.trim().toUpperCase();

    if (row.entityType == 'app_settings' &&
        isLocalOnlySettingKey(row.entityId)) {
      return OutboxExpansion(outboxRow: row, ops: const []);
    }

    if (row.entityType == 'app_settings' &&
        (op == 'UPSERT' || op == 'INSERT')) {
      final setting = await (db.select(db.appSettings)
            ..where((t) => t.key.equals(row.entityId)))
          .getSingleOrNull();
      if (setting != null) {
        return OutboxExpansion(
          outboxRow: row,
          ops: [
            SyncPushOp(
              opId: row.id,
              entityType: 'app_settings',
              entityId: setting.key,
              operation: op,
              clientUpdatedAt: setting.updatedAt,
              payload: {
                'key': setting.key,
                'value': setting.value,
                'updated_at': setting.updatedAt,
                'device_id': _resolveDeviceId(setting.deviceId, deviceId),
              },
            ),
          ],
        );
      }
    }

    if (row.entityType == 'products' && (op == 'UPSERT' || op == 'INSERT')) {
      final prod = await (db.select(db.products)
            ..where((t) => t.id.equals(row.entityId)))
          .getSingleOrNull();
      if (prod != null) {
        final pendingDeltas = await _pendingStockDeltas(db, prod.id);
        final initialProductStock = prod.stock - pendingDeltas.productDelta;
        final ops = <SyncPushOp>[];
        if (prod.categoryId != null && prod.categoryId!.isNotEmpty) {
          final cat = await (db.select(db.categories)
                ..where((t) => t.id.equals(prod.categoryId!)))
              .getSingleOrNull();
          if (cat != null) {
            ops.add(
              SyncPushOp(
                opId: '${row.id}:cat:${cat.id}',
                entityType: 'categories',
                entityId: cat.id,
                operation: 'UPSERT',
                clientUpdatedAt: cat.updatedAt,
                payload: {
                  'id': cat.id,
                  'name': cat.name,
                  'color_value': cat.colorValue,
                  'sort_order': cat.sortOrder,
                  'updated_at': cat.updatedAt,
                  'deleted_at': cat.deletedAt,
                  'device_id': _resolveDeviceId(cat.deviceId, deviceId),
                },
              ),
            );
          }
        }

        ops.add(
          SyncPushOp(
            opId: row.id,
            entityType: 'products',
            entityId: prod.id,
            operation: 'UPSERT',
            clientUpdatedAt: prod.updatedAt,
            payload: {
              'id': prod.id,
              'name': prod.name,
              'sku': prod.sku,
              'barcode': prod.barcode,
              'category_id': prod.categoryId,
              'sales_price': prod.salesPrice,
              'product_cost': prod.productCost,
              'stock': initialProductStock,
              'warning_limit': prod.warningLimit,
              'unit': prod.unit,
              'is_featured': prod.isFeatured,
              'unlimited': prod.unlimited,
              'has_variants': prod.hasVariants,
              'wholesale_enabled': prod.wholesaleEnabled,
              'image_key': prod.imageKey,
              'updated_at': prod.updatedAt,
              'deleted_at': prod.deletedAt,
              'device_id': _resolveDeviceId(prod.deviceId, deviceId),
            },
          ),
        );

        final variants = await (db.select(db.productVariants)
              ..where((t) => t.parentProductId.equals(prod.id)))
            .get();
        for (final v in variants) {
          final initialVariantStock =
              v.stock - (pendingDeltas.byVariant[v.id] ?? 0);
          ops.add(
            SyncPushOp(
              opId: '${row.id}:var:${v.id}',
              entityType: 'product_variants',
              entityId: v.id,
              operation: 'UPSERT',
              clientUpdatedAt: v.updatedAt,
              payload: {
                'id': v.id,
                'parent_product_id': v.parentProductId,
                'parent_sku': v.parentSku,
                'name': v.name,
                'sku': v.sku,
                'barcode': v.barcode,
                'sales_price': v.salesPrice,
                'product_cost': v.productCost,
                'stock': initialVariantStock,
                'warning_limit': v.warningLimit,
                'unit': v.unit,
                'unlimited': v.unlimited,
                'image_key': v.imageKey,
                'updated_at': v.updatedAt,
                'deleted_at': v.deletedAt,
                'device_id': _resolveDeviceId(v.deviceId, deviceId),
              },
            ),
          );
        }

        final wholesales = await (db.select(db.productWholesales)
              ..where((t) => t.productId.equals(prod.id)))
            .get();
        for (final w in wholesales) {
          ops.add(
            SyncPushOp(
              opId: '${row.id}:ws:${w.id}',
              entityType: 'product_wholesales',
              entityId: w.id,
              operation: 'UPSERT',
              clientUpdatedAt: w.updatedAt,
              payload: {
                'id': w.id,
                'product_id': w.productId,
                'variant_id': w.variantId,
                'parent_sku': w.parentSku,
                'minimum_qty': w.minimumQty,
                'sales_price': w.salesPrice,
                'updated_at': w.updatedAt,
                'deleted_at': w.deletedAt,
                'device_id': _resolveDeviceId(w.deviceId, deviceId),
              },
            ),
          );
        }

        final options = await (db.select(db.productOptions)
              ..where((t) => t.productId.equals(prod.id)))
            .get();
        for (final o in options) {
          ops.add(
            SyncPushOp(
              opId: '${row.id}:opt:${o.id}',
              entityType: 'product_options',
              entityId: o.id,
              operation: 'UPSERT',
              clientUpdatedAt: o.updatedAt,
              payload: {
                'id': o.id,
                'product_id': o.productId,
                'parent_sku': o.parentSku,
                'title': o.title,
                'name': o.name,
                'sales_price': o.salesPrice,
                'product_cost': o.productCost,
                'updated_at': o.updatedAt,
                'deleted_at': o.deletedAt,
                'device_id': _resolveDeviceId(o.deviceId, deviceId),
              },
            ),
          );
        }

        return OutboxExpansion(outboxRow: row, ops: ops);
      }
    }

    if (row.entityType == 'transactions' && (op == 'INSERT' || op == 'UPSERT')) {
      final trx = await (db.select(db.transactions)
            ..where((t) => t.id.equals(row.entityId)))
          .getSingleOrNull();
      if (trx != null) {
        final ops = <SyncPushOp>[
          SyncPushOp(
            opId: row.id,
            entityType: 'transactions',
            entityId: trx.id,
            operation: op,
            clientUpdatedAt: trx.updatedAt,
            payload: {
              'id': trx.id,
              'invoice': trx.invoice,
              'type': trx.type,
              'status': trx.status,
              'subtotal': trx.subtotal,
              'discount_amount': trx.discountAmount,
              'shipping_fee': trx.shippingFee,
              'service_fee': trx.serviceFee,
              'tax_amount': trx.taxAmount,
              'total': trx.total,
              'total_cost': trx.totalCost,
              'paid': trx.paid,
              'change_amount': trx.changeAmount,
              'payment_method': trx.paymentMethod,
              'customer_id': trx.customerId,
              'customer_name': trx.customerName,
              'note': trx.note,
              'print_note': trx.printNote,
              'queue_number': trx.queueNumber,
              'created_at': trx.createdAt,
              'updated_at': trx.updatedAt,
              'deleted_at': trx.deletedAt,
              'device_id': _resolveDeviceId(trx.deviceId, deviceId),
            },
          ),
        ];

        final items = await (db.select(db.transactionItems)
              ..where((t) => t.transactionId.equals(trx.id)))
            .get();
        for (final item in items) {
          ops.add(
            SyncPushOp(
              opId: '${row.id}:item:${item.id}',
              entityType: 'transaction_items',
              entityId: item.id,
              operation: 'INSERT',
              payload: {
                'id': item.id,
                'transaction_id': item.transactionId,
                'product_id': item.productId,
                'variant_id': item.variantId,
                'product_name': item.productName,
                'category_name': item.categoryName,
                'sku': item.sku,
                'unit': item.unit,
                'unit_price': item.unitPrice,
                'cost_price': item.costPrice,
                'qty': item.qty,
                'discount_amount': item.discountAmount,
                'subtotal': item.subtotal,
                'options_json': item.optionsJson,
              },
            ),
          );
        }

        final payments = await (db.select(db.transactionPayments)
              ..where((t) => t.transactionId.equals(trx.id)))
            .get();
        for (final pay in payments) {
          ops.add(
            SyncPushOp(
              opId: '${row.id}:pay:${pay.id}',
              entityType: 'transaction_payments',
              entityId: pay.id,
              operation: 'INSERT',
              payload: {
                'id': pay.id,
                'transaction_id': pay.transactionId,
                'amount': pay.amount,
                'method': pay.method,
                'note': pay.note,
                'paid_at': pay.paidAt,
                'device_id': _resolveDeviceId(pay.deviceId, deviceId),
              },
            ),
          );
        }

        return OutboxExpansion(outboxRow: row, ops: ops);
      }
    }

    if (row.entityType == 'discounts' && (op == 'UPSERT' || op == 'INSERT')) {
      final discount = await (db.select(db.discounts)
            ..where((t) => t.id.equals(row.entityId)))
          .getSingleOrNull();
      if (discount != null) {
        final links = await (db.select(db.discountProducts)
              ..where(
                (t) =>
                    t.discountId.equals(discount.id) & t.deletedAt.isNull(),
              ))
            .get();
        return OutboxExpansion(
          outboxRow: row,
          ops: [
            SyncPushOp(
              opId: row.id,
              entityType: 'discounts',
              entityId: discount.id,
              operation: 'UPSERT',
              clientUpdatedAt: discount.updatedAt,
              payload: {
                'id': discount.id,
                'name': discount.name,
                'promo_code': discount.promoCode,
                'description': discount.description,
                'is_percent': discount.isPercent,
                'value': discount.value,
                'restrict_to_products': discount.restrictToProducts,
                'product_ids':
                    links.map((link) => link.productId).toList(growable: false),
                'updated_at': discount.updatedAt,
                'deleted_at': discount.deletedAt,
                'device_id': _resolveDeviceId(discount.deviceId, deviceId),
              },
            ),
          ],
        );
      }
    }

    final payload = Map<String, Object?>.from(fallbackPayload);
    payload.putIfAbsent('device_id', () => deviceId);
    final updatedAt = payload['updated_at'];
    return OutboxExpansion(
      outboxRow: row,
      ops: [
        SyncPushOp(
          opId: row.id,
          entityType: row.entityType,
          entityId: row.entityId,
          operation: op,
          payload: payload,
          clientUpdatedAt: updatedAt is num ? updatedAt.round() : row.updatedAt,
        ),
      ],
    );
  }

  /// Packs whole [OutboxExpansion] groups into chunks so total ops per request
  /// stays within [maxOpsPerChunk] without splitting parent/child groups.
  static List<List<OutboxExpansion>> chunkExpansions(
    List<OutboxExpansion> expansions, {
    int maxOpsPerChunk = 250,
  }) {
    final chunks = <List<OutboxExpansion>>[];
    var current = <OutboxExpansion>[];
    var currentOpCount = 0;

    for (final expansion in expansions) {
      if (expansion.ops.isEmpty) continue;
      if (current.isNotEmpty &&
          currentOpCount + expansion.ops.length > maxOpsPerChunk) {
        chunks.add(current);
        current = <OutboxExpansion>[];
        currentOpCount = 0;
      }
      current.add(expansion);
      currentOpCount += expansion.ops.length;
    }

    if (current.isNotEmpty) {
      chunks.add(current);
    }
    return chunks;
  }

  static Future<void> markSent(AppDatabase db, List<String> ids) async {
    if (ids.isEmpty) return;
    await (db.delete(db.syncOutbox)..where((t) => t.id.isIn(ids))).go();
  }

  static Future<void> markRetry(
    AppDatabase db,
    String id,
    String error,
  ) async {
    final row = await (db.select(db.syncOutbox)
          ..where((t) => t.id.equals(id)))
        .getSingleOrNull();
    if (row == null) return;
    await (db.update(db.syncOutbox)..where((t) => t.id.equals(id))).write(
      SyncOutboxCompanion(
        status: const Value('PENDING'),
        retryCount: Value(row.retryCount + 1),
        lastError: Value(error),
        updatedAt: Value(DateTime.now().millisecondsSinceEpoch),
      ),
    );
  }

  static Future<void> markFailed(
    AppDatabase db,
    String id,
    String error,
  ) async {
    await (db.update(db.syncOutbox)..where((t) => t.id.equals(id))).write(
      SyncOutboxCompanion(
        status: const Value('FAILED'),
        lastError: Value(error),
        updatedAt: Value(DateTime.now().millisecondsSinceEpoch),
      ),
    );
  }

  static Future<({double productDelta, Map<String, double> byVariant})>
  _pendingStockDeltas(AppDatabase db, String productId) async {
    final rows = await (db.select(db.syncOutbox)
          ..where(
            (t) =>
                t.entityType.equals('stock_movements') &
                t.status.equals('PENDING'),
          ))
        .get();
    var productDelta = 0.0;
    final byVariant = <String, double>{};
    for (final row in rows) {
      final payload = _decodePayload(row.payloadJson);
      if (payload['product_id'] != productId) continue;
      final rawDelta = payload['delta'];
      final delta = rawDelta is num
          ? rawDelta.toDouble()
          : double.tryParse(rawDelta?.toString() ?? '') ?? 0.0;
      final variantId = payload['variant_id'];
      if (variantId is String && variantId.isNotEmpty) {
        byVariant[variantId] = (byVariant[variantId] ?? 0.0) + delta;
      } else {
        productDelta += delta;
      }
    }
    return (productDelta: productDelta, byVariant: byVariant);
  }

  static Map<String, Object?> _decodePayload(String raw) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        return Map<String, Object?>.from(decoded);
      }
    } catch (_) {
      // Fallback to empty object.
    }
    return <String, Object?>{};
  }

  static String _resolveDeviceId(String stored, String fallback) {
    final trimmed = stored.trim();
    if (trimmed.isEmpty || trimmed == 'local') return fallback;
    return trimmed;
  }
}
