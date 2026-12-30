import 'package:drift/drift.dart';

import '../../models.dart';
import '../local/app_database.dart';
import 'repository_helpers.dart';

class PaymentMethodRepository {
  PaymentMethodRepository(this.db);

  final AppDatabase db;

  PaymentMethodItem _toDomain(PaymentMethodRow row) => PaymentMethodItem(
        id: row.id,
        name: row.name,
        isDefault: row.isDefault,
      );

  Future<List<PaymentMethodItem>> getAll() async {
    final rows = await (db.select(db.paymentMethods)
          ..where((t) => t.deletedAt.isNull())
          ..orderBy([
            (t) => OrderingTerm.desc(t.isDefault),
            (t) => OrderingTerm.asc(t.name),
          ]))
        .get();
    return rows.map(_toDomain).toList();
  }

  Future<void> upsert(
    PaymentMethodItem item, {
    bool recordOutbox = true,
  }) async {
    final ts = nowMs();
    final isCash = item.name.trim().toLowerCase() == 'cash';
    await db.transaction(() async {
      await db.into(db.paymentMethods).insertOnConflictUpdate(
            PaymentMethodsCompanion.insert(
              id: item.id,
              name: item.name.trim(),
              isDefault: Value(item.isDefault || isCash),
              updatedAt: ts,
              deletedAt: const Value(null),
            ),
          );
      if (recordOutbox) {
        await recordSyncOutbox(
          db,
          entityType: 'payment_methods',
          entityId: item.id,
          operation: 'UPSERT',
          payload: {
            'id': item.id,
            'name': item.name.trim(),
            'is_default': item.isDefault || isCash,
            'updated_at': ts,
          },
        );
      }
    });
  }

  Future<void> upsertBatch(
    List<PaymentMethodItem> items, {
    bool recordOutbox = false,
  }) async {
    if (items.isEmpty) return;
    final ts = nowMs();
    await db.transaction(() async {
      await db.batch((batch) {
        for (final item in items) {
          final isCash = item.name.trim().toLowerCase() == 'cash';
          batch.insert(
            db.paymentMethods,
            PaymentMethodsCompanion.insert(
              id: item.id,
              name: item.name.trim(),
              isDefault: Value(item.isDefault || isCash),
              updatedAt: ts,
              deletedAt: const Value(null),
            ),
            mode: InsertMode.insertOrReplace,
          );
        }
      });
      if (recordOutbox) {
        for (final item in items) {
          final isCash = item.name.trim().toLowerCase() == 'cash';
          await recordSyncOutbox(
            db,
            entityType: 'payment_methods',
            entityId: item.id,
            operation: 'UPSERT',
            payload: {
              'id': item.id,
              'name': item.name.trim(),
              'is_default': item.isDefault || isCash,
              'updated_at': ts,
            },
          );
        }
      }
    });
  }

  /// Soft deletes a payment method. Returns `false` if it does not exist or is
  /// protected (`isDefault == true` or named `'Cash'`).
  Future<bool> softDelete(String id, {bool recordOutbox = true}) async {
    final existing = await (db.select(db.paymentMethods)
          ..where((t) => t.id.equals(id) & t.deletedAt.isNull()))
        .getSingleOrNull();
    if (existing == null) return false;
    if (existing.isDefault || existing.name.trim().toLowerCase() == 'cash') {
      return false;
    }

    final ts = nowMs();
    await db.transaction(() async {
      await (db.update(db.paymentMethods)..where((t) => t.id.equals(id))).write(
        PaymentMethodsCompanion(
          deletedAt: Value(ts),
          updatedAt: Value(ts),
        ),
      );
      if (recordOutbox) {
        await recordSyncOutbox(
          db,
          entityType: 'payment_methods',
          entityId: id,
          operation: 'DELETE',
          payload: {'id': id, 'deleted_at': ts, 'updated_at': ts},
        );
      }
    });
    return true;
  }
}
