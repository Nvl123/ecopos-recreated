import 'package:drift/drift.dart';

import '../../models.dart';
import '../local/app_database.dart';
import 'repository_helpers.dart';

class DiscountRepository {
  DiscountRepository(this.db);

  final AppDatabase db;

  Future<List<DiscountItem>> getAll() async {
    final rows = await (db.select(db.discounts)
          ..where((t) => t.deletedAt.isNull())
          ..orderBy([(t) => OrderingTerm.asc(t.name)]))
        .get();
    if (rows.isEmpty) return [];

    final ids = rows.map((r) => r.id).toList();
    final linkRows = await (db.select(db.discountProducts)
          ..where((t) => t.discountId.isIn(ids) & t.deletedAt.isNull()))
        .get();
    final linksByDiscount = <String, List<String>>{};
    for (final link in linkRows) {
      linksByDiscount
          .putIfAbsent(link.discountId, () => [])
          .add(link.productId);
    }

    return rows
        .map(
          (row) => DiscountItem(
            id: row.id,
            name: row.name,
            promoCode: row.promoCode,
            description: row.description,
            isPercent: row.isPercent,
            value: row.value.round(),
            restrictToProducts: row.restrictToProducts,
            productIds: linksByDiscount[row.id] ?? const [],
          ),
        )
        .toList();
  }

  Future<DiscountItem?> getById(String id) async {
    final row = await (db.select(db.discounts)
          ..where((t) => t.id.equals(id) & t.deletedAt.isNull()))
        .getSingleOrNull();
    if (row == null) return null;

    final links = await (db.select(db.discountProducts)
          ..where((t) => t.discountId.equals(id) & t.deletedAt.isNull()))
        .get();
    return DiscountItem(
      id: row.id,
      name: row.name,
      promoCode: row.promoCode,
      description: row.description,
      isPercent: row.isPercent,
      value: row.value.round(),
      restrictToProducts: row.restrictToProducts,
      productIds: links.map((l) => l.productId).toList(),
    );
  }

  Future<void> upsert(
    DiscountItem discount, {
    bool recordOutbox = true,
  }) async {
    final ts = nowMs();
    await db.transaction(() async {
      await db.into(db.discounts).insertOnConflictUpdate(
            DiscountsCompanion.insert(
              id: discount.id,
              name: discount.name.trim(),
              promoCode: Value(discount.promoCode.trim()),
              description: Value(discount.description.trim()),
              isPercent: Value(discount.isPercent),
              value: Value(discount.value.toDouble()),
              restrictToProducts: Value(discount.restrictToProducts),
              updatedAt: ts,
              deletedAt: const Value(null),
            ),
          );

      // Soft delete previous links, then reactivate/insert current ones.
      await (db.update(db.discountProducts)
            ..where((t) => t.discountId.equals(discount.id)))
          .write(
        DiscountProductsCompanion(
          deletedAt: Value(ts),
          updatedAt: Value(ts),
        ),
      );

      for (final productId in discount.productIds.toSet()) {
        await db.into(db.discountProducts).insertOnConflictUpdate(
              DiscountProductsCompanion.insert(
                discountId: discount.id,
                productId: productId,
                updatedAt: ts,
                deletedAt: const Value(null),
              ),
            );
      }

      if (recordOutbox) {
        await recordSyncOutbox(
          db,
          entityType: 'discounts',
          entityId: discount.id,
          operation: 'UPSERT',
          payload: {
            'id': discount.id,
            'name': discount.name.trim(),
            'promo_code': discount.promoCode.trim(),
            'description': discount.description.trim(),
            'is_percent': discount.isPercent,
            'value': discount.value,
            'restrict_to_products': discount.restrictToProducts,
            'product_ids': discount.productIds.toSet().toList(),
            'updated_at': ts,
          },
        );
      }
    });
  }

  Future<void> softDelete(String id, {bool recordOutbox = true}) async {
    final ts = nowMs();
    await db.transaction(() async {
      await (db.update(db.discounts)..where((t) => t.id.equals(id))).write(
        DiscountsCompanion(
          deletedAt: Value(ts),
          updatedAt: Value(ts),
        ),
      );
      await (db.update(db.discountProducts)
            ..where((t) => t.discountId.equals(id)))
          .write(
        DiscountProductsCompanion(
          deletedAt: Value(ts),
          updatedAt: Value(ts),
        ),
      );
      if (recordOutbox) {
        await recordSyncOutbox(
          db,
          entityType: 'discounts',
          entityId: id,
          operation: 'DELETE',
          payload: {'id': id, 'deleted_at': ts, 'updated_at': ts},
        );
      }
    });
  }
}
