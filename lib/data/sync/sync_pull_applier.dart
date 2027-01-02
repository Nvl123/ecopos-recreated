import 'dart:convert';

import 'package:drift/drift.dart';

import '../local/app_database.dart';
import 'sync_models.dart';
import 'sync_outbox_mapper.dart';

/// Applies paginated remote changes from `GET /sync/pull` into local SQLite
/// **without** writing back into `sync_outbox`.
class SyncPullApplier {
  const SyncPullApplier._();

  static Future<int> applyChanges(
    AppDatabase db,
    List<SyncPullChange> changes,
  ) async {
    if (changes.isEmpty) return 0;

    return db.transaction(() async {
      // Collect unpushed local stock deltas so pulling before push never
      // temporarily erases a local offline sale/adjustment.
      final pendingDeltas = await _pendingStockDeltas(db);
      var applied = 0;

      for (final change in changes) {
        final didApply = await _applyOne(db, change, pendingDeltas);
        if (didApply) applied += 1;
      }
      return applied;
    });
  }

  static Future<_PendingStockDeltas> _pendingStockDeltas(AppDatabase db) async {
    final rows = await (db.select(db.syncOutbox)
          ..where(
            (t) =>
                t.entityType.equals('stock_movements') &
                t.status.equals('PENDING'),
          ))
        .get();
    final byProduct = <String, double>{};
    final byVariant = <String, double>{};
    for (final row in rows) {
      try {
        final decoded = jsonDecode(row.payloadJson);
        if (decoded is! Map) continue;
        final delta = _toDouble(decoded['delta']);
        final variantId = _toNullableString(decoded['variant_id']);
        final productId = _toNullableString(decoded['product_id']);
        if (variantId != null) {
          byVariant[variantId] = (byVariant[variantId] ?? 0) + delta;
        } else if (productId != null) {
          byProduct[productId] = (byProduct[productId] ?? 0) + delta;
        }
      } catch (_) {
        // Ignore malformed outbox JSON.
      }
    }
    return _PendingStockDeltas(byProduct: byProduct, byVariant: byVariant);
  }

  static Future<bool> _applyOne(
    AppDatabase db,
    SyncPullChange change,
    _PendingStockDeltas pendingDeltas,
  ) async {
    final d = change.data;
    final remoteUpdatedAt = _toInt(d['updated_at'], change.serverUpdatedAt);
    final remoteDeletedAt = _toNullableInt(d['deleted_at']);
    final deviceId = _toString(d['device_id'], fallback: 'cloud');

    switch (change.entityType) {
      case 'app_settings':
        final key = _toString(d['key'], fallback: change.entityId);
        if (key.isEmpty || isLocalOnlySettingKey(key)) return false;
        final existing = await (db.select(db.appSettings)
              ..where((t) => t.key.equals(key)))
            .getSingleOrNull();
        if (existing != null && remoteUpdatedAt < existing.updatedAt) {
          return false;
        }
        if (change.deleted || remoteDeletedAt != null) {
          await (db.delete(db.appSettings)..where((t) => t.key.equals(key)))
              .go();
          return true;
        }
        await db.into(db.appSettings).insertOnConflictUpdate(
              AppSettingsCompanion.insert(
                key: key,
                value: _toString(d['value']),
                updatedAt: remoteUpdatedAt,
                deviceId: Value(deviceId),
              ),
            );
        return true;

      case 'categories':
        final id = _toString(d['id'], fallback: change.entityId);
        final existing = await (db.select(db.categories)
              ..where((t) => t.id.equals(id)))
            .getSingleOrNull();
        if (existing != null && remoteUpdatedAt < existing.updatedAt) {
          return false;
        }
        await db.into(db.categories).insertOnConflictUpdate(
              CategoriesCompanion.insert(
                id: id,
                name: _toString(d['name']),
                colorValue: _toInt(d['color_value']),
                sortOrder: Value(_toInt(d['sort_order'])),
                updatedAt: remoteUpdatedAt,
                deletedAt: Value(remoteDeletedAt),
                deviceId: Value(deviceId),
              ),
            );
        return true;

      case 'units':
        final id = _toString(d['id'], fallback: change.entityId);
        final existing = await (db.select(db.units)
              ..where((t) => t.id.equals(id)))
            .getSingleOrNull();
        if (existing != null && remoteUpdatedAt < existing.updatedAt) {
          return false;
        }
        await db.into(db.units).insertOnConflictUpdate(
              UnitsCompanion.insert(
                id: id,
                name: _toString(d['name']),
                isFraction: Value(_toBool(d['is_fraction'])),
                updatedAt: remoteUpdatedAt,
                deletedAt: Value(remoteDeletedAt),
                deviceId: Value(deviceId),
              ),
            );
        return true;

      case 'payment_methods':
        final id = _toString(d['id'], fallback: change.entityId);
        final existing = await (db.select(db.paymentMethods)
              ..where((t) => t.id.equals(id)))
            .getSingleOrNull();
        if (existing != null && remoteUpdatedAt < existing.updatedAt) {
          return false;
        }
        await db.into(db.paymentMethods).insertOnConflictUpdate(
              PaymentMethodsCompanion.insert(
                id: id,
                name: _toString(d['name']),
                isDefault: Value(_toBool(d['is_default'])),
                updatedAt: remoteUpdatedAt,
                deletedAt: Value(remoteDeletedAt),
                deviceId: Value(deviceId),
              ),
            );
        return true;

      case 'products':
        final id = _toString(d['id'], fallback: change.entityId);
        final existing = await (db.select(db.products)
              ..where((t) => t.id.equals(id)))
            .getSingleOrNull();
        final reconciledStock =
            _toDouble(d['stock']) + (pendingDeltas.byProduct[id] ?? 0);
        if (existing == null) {
          await db.into(db.products).insertOnConflictUpdate(
                ProductsCompanion.insert(
                  id: id,
                  name: _toString(d['name']),
                  sku: Value(_toNullableString(d['sku'])),
                  barcode: Value(_toNullableString(d['barcode'])),
                  categoryId: Value(_toNullableString(d['category_id'])),
                  salesPrice: Value(_toDouble(d['sales_price'])),
                  productCost: Value(_toDouble(d['product_cost'])),
                  stock: Value(reconciledStock),
                  warningLimit: Value(_toDouble(d['warning_limit'])),
                  unit: Value(_toString(d['unit'], fallback: 'pcs')),
                  isFeatured: Value(_toBool(d['is_featured'])),
                  unlimited: Value(_toBool(d['unlimited'], fallback: true)),
                  hasVariants: Value(_toBool(d['has_variants'])),
                  wholesaleEnabled: Value(_toBool(d['wholesale_enabled'])),
                  imageKey: Value(_toNullableString(d['image_key'])),
                  updatedAt: remoteUpdatedAt,
                  deletedAt: Value(remoteDeletedAt),
                  deviceId: Value(deviceId),
                ),
              );
          return true;
        }
        if (remoteUpdatedAt >= existing.updatedAt) {
          await db.into(db.products).insertOnConflictUpdate(
                ProductsCompanion.insert(
                  id: id,
                  name: _toString(d['name']),
                  sku: Value(_toNullableString(d['sku'])),
                  barcode: Value(_toNullableString(d['barcode'])),
                  categoryId: Value(_toNullableString(d['category_id'])),
                  salesPrice: Value(_toDouble(d['sales_price'])),
                  productCost: Value(_toDouble(d['product_cost'])),
                  stock: Value(reconciledStock),
                  warningLimit: Value(_toDouble(d['warning_limit'])),
                  unit: Value(_toString(d['unit'], fallback: 'pcs')),
                  isFeatured: Value(_toBool(d['is_featured'])),
                  unlimited: Value(_toBool(d['unlimited'], fallback: true)),
                  hasVariants: Value(_toBool(d['has_variants'])),
                  wholesaleEnabled: Value(_toBool(d['wholesale_enabled'])),
                  imageKey: Value(_toNullableString(d['image_key'])),
                  imageLocalPath: Value(existing.imageLocalPath),
                  updatedAt: remoteUpdatedAt,
                  deletedAt: Value(remoteDeletedAt),
                  deviceId: Value(deviceId),
                ),
              );
          return true;
        }
        // Authoritative stock convergence even if local metadata/sale bumped
        // local updatedAt while D1 only bumped server_updated_at via delta.
        if (existing.stock != reconciledStock) {
          await (db.update(db.products)..where((t) => t.id.equals(id))).write(
            ProductsCompanion(stock: Value(reconciledStock)),
          );
          return true;
        }
        return false;

      case 'product_variants':
        final id = _toString(d['id'], fallback: change.entityId);
        final parentProductId = _toString(d['parent_product_id']);
        if (parentProductId.isEmpty) return false;
        final parent = await (db.select(db.products)
              ..where((t) => t.id.equals(parentProductId)))
            .getSingleOrNull();
        if (parent == null) return false;
        final existing = await (db.select(db.productVariants)
              ..where((t) => t.id.equals(id)))
            .getSingleOrNull();
        final reconciledStock =
            _toDouble(d['stock']) + (pendingDeltas.byVariant[id] ?? 0);
        if (existing == null) {
          await db.into(db.productVariants).insertOnConflictUpdate(
                ProductVariantsCompanion.insert(
                  id: id,
                  parentProductId: parentProductId,
                  parentSku: Value(_toNullableString(d['parent_sku'])),
                  name: _toString(d['name']),
                  sku: Value(_toNullableString(d['sku'])),
                  barcode: Value(_toNullableString(d['barcode'])),
                  salesPrice: Value(_toDouble(d['sales_price'])),
                  productCost: Value(_toDouble(d['product_cost'])),
                  stock: Value(reconciledStock),
                  warningLimit: Value(_toDouble(d['warning_limit'])),
                  unit: Value(_toString(d['unit'], fallback: 'pcs')),
                  unlimited: Value(_toBool(d['unlimited'], fallback: true)),
                  imageKey: Value(_toNullableString(d['image_key'])),
                  updatedAt: remoteUpdatedAt,
                  deletedAt: Value(remoteDeletedAt),
                  deviceId: Value(deviceId),
                ),
              );
          return true;
        }
        if (remoteUpdatedAt >= existing.updatedAt) {
          await db.into(db.productVariants).insertOnConflictUpdate(
                ProductVariantsCompanion.insert(
                  id: id,
                  parentProductId: parentProductId,
                  parentSku: Value(_toNullableString(d['parent_sku'])),
                  name: _toString(d['name']),
                  sku: Value(_toNullableString(d['sku'])),
                  barcode: Value(_toNullableString(d['barcode'])),
                  salesPrice: Value(_toDouble(d['sales_price'])),
                  productCost: Value(_toDouble(d['product_cost'])),
                  stock: Value(reconciledStock),
                  warningLimit: Value(_toDouble(d['warning_limit'])),
                  unit: Value(_toString(d['unit'], fallback: 'pcs')),
                  unlimited: Value(_toBool(d['unlimited'], fallback: true)),
                  imageKey: Value(_toNullableString(d['image_key'])),
                  imageLocalPath: Value(existing.imageLocalPath),
                  updatedAt: remoteUpdatedAt,
                  deletedAt: Value(remoteDeletedAt),
                  deviceId: Value(deviceId),
                ),
              );
          return true;
        }
        if (existing.stock != reconciledStock) {
          await (db.update(db.productVariants)..where((t) => t.id.equals(id)))
              .write(ProductVariantsCompanion(stock: Value(reconciledStock)));
          return true;
        }
        return false;

      case 'product_wholesales':
        final id = _toString(d['id'], fallback: change.entityId);
        final productId = _toNullableString(d['product_id']);
        final variantId = _toNullableString(d['variant_id']);
        if (productId != null) {
          final parent = await (db.select(db.products)
                ..where((t) => t.id.equals(productId)))
              .getSingleOrNull();
          if (parent == null) return false;
        }
        if (variantId != null) {
          final parentVar = await (db.select(db.productVariants)
                ..where((t) => t.id.equals(variantId)))
              .getSingleOrNull();
          if (parentVar == null) return false;
        }
        final existing = await (db.select(db.productWholesales)
              ..where((t) => t.id.equals(id)))
            .getSingleOrNull();
        if (existing != null && remoteUpdatedAt < existing.updatedAt) {
          return false;
        }
        await db.into(db.productWholesales).insertOnConflictUpdate(
              ProductWholesalesCompanion.insert(
                id: id,
                productId: Value(productId),
                variantId: Value(variantId),
                parentSku: Value(_toNullableString(d['parent_sku'])),
                minimumQty: _toDouble(d['minimum_qty']),
                salesPrice: _toDouble(d['sales_price']),
                updatedAt: remoteUpdatedAt,
                deletedAt: Value(remoteDeletedAt),
                deviceId: Value(deviceId),
              ),
            );
        return true;

      case 'product_options':
        final id = _toString(d['id'], fallback: change.entityId);
        final productId = _toString(d['product_id']);
        if (productId.isEmpty) return false;
        final parent = await (db.select(db.products)
              ..where((t) => t.id.equals(productId)))
            .getSingleOrNull();
        if (parent == null) return false;
        final existing = await (db.select(db.productOptions)
              ..where((t) => t.id.equals(id)))
            .getSingleOrNull();
        if (existing != null && remoteUpdatedAt < existing.updatedAt) {
          return false;
        }
        await db.into(db.productOptions).insertOnConflictUpdate(
              ProductOptionsCompanion.insert(
                id: id,
                productId: productId,
                parentSku: Value(_toNullableString(d['parent_sku'])),
                title: Value(_toString(d['title'], fallback: 'Pilihan')),
                name: _toString(d['name']),
                salesPrice: Value(_toDouble(d['sales_price'])),
                productCost: Value(_toDouble(d['product_cost'])),
                updatedAt: remoteUpdatedAt,
                deletedAt: Value(remoteDeletedAt),
                deviceId: Value(deviceId),
              ),
            );
        return true;

      case 'customers':
        final id = _toString(d['id'], fallback: change.entityId);
        final existing = await (db.select(db.customers)
              ..where((t) => t.id.equals(id)))
            .getSingleOrNull();
        if (existing != null && remoteUpdatedAt < existing.updatedAt) {
          return false;
        }
        await db.into(db.customers).insertOnConflictUpdate(
              CustomersCompanion.insert(
                id: id,
                name: _toString(d['name']),
                phone: Value(_toString(d['phone'])),
                barcode: Value(_toString(d['barcode'])),
                email: Value(_toString(d['email'])),
                address: Value(_toString(d['address'])),
                updatedAt: remoteUpdatedAt,
                deletedAt: Value(remoteDeletedAt),
                deviceId: Value(deviceId),
              ),
            );
        return true;

      case 'discounts':
        final id = _toString(d['id'], fallback: change.entityId);
        final existing = await (db.select(db.discounts)
              ..where((t) => t.id.equals(id)))
            .getSingleOrNull();
        if (existing != null && remoteUpdatedAt < existing.updatedAt) {
          return false;
        }
        await db.into(db.discounts).insertOnConflictUpdate(
              DiscountsCompanion.insert(
                id: id,
                name: _toString(d['name']),
                promoCode: Value(_toString(d['promo_code'])),
                description: Value(_toString(d['description'])),
                isPercent: Value(_toBool(d['is_percent'])),
                value: Value(_toDouble(d['value'])),
                restrictToProducts: Value(_toBool(d['restrict_to_products'])),
                updatedAt: remoteUpdatedAt,
                deletedAt: Value(remoteDeletedAt),
                deviceId: Value(deviceId),
              ),
            );
        return true;

      case 'discount_products':
        final discountId = _toString(d['discount_id']);
        final productId = _toString(d['product_id']);
        if (discountId.isEmpty || productId.isEmpty) return false;
        final hasDiscount = await (db.select(db.discounts)
              ..where((t) => t.id.equals(discountId)))
            .getSingleOrNull();
        final hasProduct = await (db.select(db.products)
              ..where((t) => t.id.equals(productId)))
            .getSingleOrNull();
        if (hasDiscount == null || hasProduct == null) return false;
        final existing = await (db.select(db.discountProducts)
              ..where(
                (t) =>
                    t.discountId.equals(discountId) &
                    t.productId.equals(productId),
              ))
            .getSingleOrNull();
        if (existing != null && remoteUpdatedAt < existing.updatedAt) {
          return false;
        }
        await db.into(db.discountProducts).insertOnConflictUpdate(
              DiscountProductsCompanion.insert(
                discountId: discountId,
                productId: productId,
                updatedAt: remoteUpdatedAt,
                deletedAt: Value(remoteDeletedAt),
              ),
            );
        return true;

      case 'transactions':
        final id = _toString(d['id'], fallback: change.entityId);
        final existing = await (db.select(db.transactions)
              ..where((t) => t.id.equals(id)))
            .getSingleOrNull();
        final remotePaid = _toDouble(d['paid']);
        final remoteStatus = _toString(d['status'], fallback: 'LUNAS');
        if (existing == null) {
          await db.into(db.transactions).insertOnConflictUpdate(
                TransactionsCompanion.insert(
                  id: id,
                  invoice: _toString(d['invoice']),
                  type: Value(_toString(d['type'], fallback: 'INCOME')),
                  status: Value(remoteStatus),
                  subtotal: Value(_toDouble(d['subtotal'])),
                  discountAmount: Value(_toDouble(d['discount_amount'])),
                  shippingFee: Value(_toDouble(d['shipping_fee'])),
                  serviceFee: Value(_toDouble(d['service_fee'])),
                  taxAmount: Value(_toDouble(d['tax_amount'])),
                  total: Value(_toDouble(d['total'])),
                  totalCost: Value(_toDouble(d['total_cost'])),
                  paid: Value(remotePaid),
                  changeAmount: Value(_toDouble(d['change_amount'])),
                  paymentMethod: Value(
                    _toString(d['payment_method'], fallback: 'Cash'),
                  ),
                  customerId: Value(_toNullableString(d['customer_id'])),
                  customerName: Value(
                    _toString(d['customer_name'], fallback: 'Tidak ada'),
                  ),
                  note: Value(_toString(d['note'])),
                  printNote: Value(_toBool(d['print_note'], fallback: true)),
                  queueNumber: Value(_toNullableInt(d['queue_number'])),
                  createdAt: _toInt(d['created_at'], remoteUpdatedAt),
                  updatedAt: remoteUpdatedAt,
                  deletedAt: Value(remoteDeletedAt),
                  deviceId: Value(deviceId),
                ),
              );
          return true;
        }
        if (remoteUpdatedAt >= existing.updatedAt ||
            remotePaid > existing.paid ||
            remoteStatus == 'DIBATALKAN') {
          await (db.update(db.transactions)..where((t) => t.id.equals(id)))
              .write(
            TransactionsCompanion(
              status: Value(
                existing.status == 'DIBATALKAN' ? 'DIBATALKAN' : remoteStatus,
              ),
              paid: Value(
                remotePaid > existing.paid ? remotePaid : existing.paid,
              ),
              changeAmount: Value(_toDouble(d['change_amount'])),
              note: Value(_toString(d['note'], fallback: existing.note)),
              updatedAt: Value(
                remoteUpdatedAt > existing.updatedAt
                    ? remoteUpdatedAt
                    : existing.updatedAt,
              ),
              deletedAt: Value(remoteDeletedAt ?? existing.deletedAt),
            ),
          );
          return true;
        }
        return false;

      case 'transaction_items':
        final id = _toString(d['id'], fallback: change.entityId);
        final transactionId = _toString(d['transaction_id']);
        if (transactionId.isEmpty) return false;
        final parentTrx = await (db.select(db.transactions)
              ..where((t) => t.id.equals(transactionId)))
            .getSingleOrNull();
        if (parentTrx == null) return false;
        final inserted = await db.into(db.transactionItems).insert(
              TransactionItemsCompanion.insert(
                id: id,
                transactionId: transactionId,
                productId: Value(_toNullableString(d['product_id'])),
                variantId: Value(_toNullableString(d['variant_id'])),
                productName: _toString(d['product_name']),
                categoryName: Value(
                  _toString(d['category_name'], fallback: 'Tanpa Kategori'),
                ),
                sku: Value(_toNullableString(d['sku'])),
                unit: Value(_toString(d['unit'], fallback: 'pcs')),
                unitPrice: Value(_toDouble(d['unit_price'])),
                costPrice: Value(_toDouble(d['cost_price'])),
                qty: Value(_toDouble(d['qty'], fallback: 1)),
                discountAmount: Value(_toDouble(d['discount_amount'])),
                subtotal: Value(_toDouble(d['subtotal'])),
                optionsJson: Value(
                  _toString(d['options_json'], fallback: '[]'),
                ),
              ),
              mode: InsertMode.insertOrIgnore,
            );
        return inserted > 0;

      case 'transaction_payments':
        final id = _toString(d['id'], fallback: change.entityId);
        final transactionId = _toString(d['transaction_id']);
        if (transactionId.isEmpty) return false;
        final parentTrx = await (db.select(db.transactions)
              ..where((t) => t.id.equals(transactionId)))
            .getSingleOrNull();
        if (parentTrx == null) return false;
        final inserted = await db.into(db.transactionPayments).insert(
              TransactionPaymentsCompanion.insert(
                id: id,
                transactionId: transactionId,
                amount: _toDouble(d['amount']),
                method: _toString(d['method'], fallback: 'Cash'),
                note: Value(_toString(d['note'])),
                paidAt: _toInt(d['paid_at'], change.serverUpdatedAt),
                deviceId: Value(deviceId),
              ),
              mode: InsertMode.insertOrIgnore,
            );
        return inserted > 0;

      case 'stock_movements':
        final id = _toString(d['id'], fallback: change.entityId);
        final productId = _toString(d['product_id']);
        if (productId.isEmpty) return false;
        final parentProduct = await (db.select(db.products)
              ..where((t) => t.id.equals(productId)))
            .getSingleOrNull();
        if (parentProduct == null) return false;
        final inserted = await db.into(db.stockMovements).insert(
              StockMovementsCompanion.insert(
                id: id,
                productId: productId,
                variantId: Value(_toNullableString(d['variant_id'])),
                delta: _toDouble(d['delta']),
                reason: _toString(d['reason'], fallback: 'MANUAL_ADJUST'),
                refId: Value(_toNullableString(d['ref_id'])),
                note: Value(_toString(d['note'])),
                createdAt: _toInt(d['created_at'], change.serverUpdatedAt),
                deviceId: Value(deviceId),
              ),
              mode: InsertMode.insertOrIgnore,
            );
        return inserted > 0;

      default:
        return false;
    }
  }
}

class _PendingStockDeltas {
  const _PendingStockDeltas({
    required this.byProduct,
    required this.byVariant,
  });

  final Map<String, double> byProduct;
  final Map<String, double> byVariant;
}

String _toString(Object? value, {String fallback = ''}) {
  if (value is String) return value;
  if (value is num || value is bool) return value.toString();
  return fallback;
}

String? _toNullableString(Object? value) {
  if (value == null) return null;
  final s = value is String ? value : value.toString();
  return s.isEmpty ? null : s;
}

int _toInt(Object? value, [int fallback = 0]) {
  if (value is int) return value;
  if (value is num) return value.truncate();
  if (value is String) return int.tryParse(value) ?? fallback;
  return fallback;
}

int? _toNullableInt(Object? value) {
  if (value == null) return null;
  if (value is int) return value;
  if (value is num) return value.truncate();
  if (value is String) return int.tryParse(value);
  return null;
}

double _toDouble(Object? value, {double fallback = 0}) {
  if (value is double) return value;
  if (value is num) return value.toDouble();
  if (value is String) return double.tryParse(value) ?? fallback;
  return fallback;
}

bool _toBool(Object? value, {bool fallback = false}) {
  if (value is bool) return value;
  if (value is num) return value != 0;
  if (value is String) {
    final normalized = value.trim().toLowerCase();
    if (normalized == 'true' || normalized == '1' || normalized == 'yes') {
      return true;
    }
    if (normalized == 'false' || normalized == '0' || normalized == 'no') {
      return false;
    }
  }
  return fallback;
}
