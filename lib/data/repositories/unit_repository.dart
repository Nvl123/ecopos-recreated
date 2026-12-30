import 'package:drift/drift.dart';

import '../../models.dart';
import '../local/app_database.dart';
import 'repository_helpers.dart';

class UnitRepository {
  UnitRepository(this.db);

  final AppDatabase db;

  UnitItem _toDomain(UnitRow row) => UnitItem(
        id: row.id,
        name: row.name,
        isFraction: row.isFraction,
      );

  Future<List<UnitItem>> getAll() async {
    final rows = await (db.select(db.units)
          ..where((t) => t.deletedAt.isNull())
          ..orderBy([(t) => OrderingTerm.asc(t.name)]))
        .get();
    return rows.map(_toDomain).toList();
  }

  Future<UnitItem?> findByName(String name) async {
    final target = name.trim().toLowerCase();
    if (target.isEmpty) return null;
    final rows =
        await (db.select(db.units)..where((t) => t.deletedAt.isNull())).get();
    for (final row in rows) {
      if (row.name.trim().toLowerCase() == target) return _toDomain(row);
    }
    return null;
  }

  Future<void> upsert(UnitItem item, {bool recordOutbox = true}) async {
    final ts = nowMs();
    await db.transaction(() async {
      await db.into(db.units).insertOnConflictUpdate(
            UnitsCompanion.insert(
              id: item.id,
              name: item.name.trim(),
              isFraction: Value(item.isFraction),
              updatedAt: ts,
              deletedAt: const Value(null),
            ),
          );
      if (recordOutbox) {
        await recordSyncOutbox(
          db,
          entityType: 'units',
          entityId: item.id,
          operation: 'UPSERT',
          payload: {
            'id': item.id,
            'name': item.name.trim(),
            'is_fraction': item.isFraction,
            'updated_at': ts,
          },
        );
      }
    });
  }

  Future<void> upsertBatch(
    List<UnitItem> items, {
    bool recordOutbox = false,
  }) async {
    if (items.isEmpty) return;
    final ts = nowMs();
    await db.transaction(() async {
      await db.batch((batch) {
        for (final item in items) {
          batch.insert(
            db.units,
            UnitsCompanion.insert(
              id: item.id,
              name: item.name.trim(),
              isFraction: Value(item.isFraction),
              updatedAt: ts,
              deletedAt: const Value(null),
            ),
            mode: InsertMode.insertOrReplace,
          );
        }
      });
      if (recordOutbox) {
        for (final item in items) {
          await recordSyncOutbox(
            db,
            entityType: 'units',
            entityId: item.id,
            operation: 'UPSERT',
            payload: {
              'id': item.id,
              'name': item.name.trim(),
              'is_fraction': item.isFraction,
              'updated_at': ts,
            },
          );
        }
      }
    });
  }

  Future<void> softDelete(String id, {bool recordOutbox = true}) async {
    final ts = nowMs();
    await db.transaction(() async {
      await (db.update(db.units)..where((t) => t.id.equals(id))).write(
        UnitsCompanion(
          deletedAt: Value(ts),
          updatedAt: Value(ts),
        ),
      );
      if (recordOutbox) {
        await recordSyncOutbox(
          db,
          entityType: 'units',
          entityId: id,
          operation: 'DELETE',
          payload: {'id': id, 'deleted_at': ts, 'updated_at': ts},
        );
      }
    });
  }
}
