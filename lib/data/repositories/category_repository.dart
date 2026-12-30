import 'package:drift/drift.dart';
import 'package:flutter/material.dart';

import '../../models.dart';
import '../local/app_database.dart';
import 'repository_helpers.dart';

class CategoryRepository {
  CategoryRepository(this.db);

  final AppDatabase db;

  CategoryItem _toDomain(CategoryRow row) => CategoryItem(
        id: row.id,
        name: row.name,
        color: Color(row.colorValue),
      );

  Future<List<CategoryItem>> getAll() async {
    final rows = await (db.select(db.categories)
          ..where((t) => t.deletedAt.isNull())
          ..orderBy([
            (t) => OrderingTerm.asc(t.sortOrder),
            (t) => OrderingTerm.asc(t.name),
          ]))
        .get();
    return rows.map(_toDomain).toList();
  }

  Future<CategoryItem?> findByName(String name) async {
    final target = name.trim().toLowerCase();
    if (target.isEmpty) return null;
    final rows = await (db.select(db.categories)
          ..where((t) => t.deletedAt.isNull()))
        .get();
    for (final row in rows) {
      if (row.name.trim().toLowerCase() == target) return _toDomain(row);
    }
    return null;
  }

  Future<void> upsert(
    CategoryItem item, {
    int? sortOrder,
    bool recordOutbox = true,
  }) async {
    final ts = nowMs();
    await db.transaction(() async {
      final existing = await (db.select(db.categories)
            ..where((t) => t.id.equals(item.id)))
          .getSingleOrNull();
      final order = sortOrder ?? existing?.sortOrder ?? 0;

      await db.into(db.categories).insertOnConflictUpdate(
            CategoriesCompanion.insert(
              id: item.id,
              name: item.name.trim(),
              colorValue: item.color.toARGB32(),
              sortOrder: Value(order),
              updatedAt: ts,
              deletedAt: const Value(null),
            ),
          );

      if (recordOutbox) {
        await recordSyncOutbox(
          db,
          entityType: 'categories',
          entityId: item.id,
          operation: 'UPSERT',
          payload: {
            'id': item.id,
            'name': item.name.trim(),
            'color_value': item.color.toARGB32(),
            'sort_order': order,
            'updated_at': ts,
          },
        );
      }
    });
  }

  Future<void> upsertBatch(
    List<CategoryItem> items, {
    bool recordOutbox = false,
  }) async {
    if (items.isEmpty) return;
    final ts = nowMs();
    await db.transaction(() async {
      await db.batch((batch) {
        for (var i = 0; i < items.length; i++) {
          final item = items[i];
          batch.insert(
            db.categories,
            CategoriesCompanion.insert(
              id: item.id,
              name: item.name.trim(),
              colorValue: item.color.toARGB32(),
              sortOrder: Value(i),
              updatedAt: ts,
              deletedAt: const Value(null),
            ),
            mode: InsertMode.insertOrReplace,
          );
        }
      });

      if (recordOutbox) {
        for (var i = 0; i < items.length; i++) {
          final item = items[i];
          await recordSyncOutbox(
            db,
            entityType: 'categories',
            entityId: item.id,
            operation: 'UPSERT',
            payload: {
              'id': item.id,
              'name': item.name.trim(),
              'color_value': item.color.toARGB32(),
              'sort_order': i,
              'updated_at': ts,
            },
          );
        }
      }
    });
  }

  Future<void> reorder(
    List<String> orderedIds, {
    bool recordOutbox = true,
  }) async {
    final ts = nowMs();
    await db.transaction(() async {
      for (var i = 0; i < orderedIds.length; i++) {
        final id = orderedIds[i];
        await (db.update(db.categories)..where((t) => t.id.equals(id))).write(
          CategoriesCompanion(
            sortOrder: Value(i),
            updatedAt: Value(ts),
          ),
        );
        if (recordOutbox) {
          await recordSyncOutbox(
            db,
            entityType: 'categories',
            entityId: id,
            operation: 'REORDER',
            payload: {'id': id, 'sort_order': i, 'updated_at': ts},
          );
        }
      }
    });
  }

  Future<void> softDelete(String id, {bool recordOutbox = true}) async {
    final ts = nowMs();
    await db.transaction(() async {
      await (db.update(db.categories)..where((t) => t.id.equals(id))).write(
        CategoriesCompanion(
          deletedAt: Value(ts),
          updatedAt: Value(ts),
        ),
      );
      if (recordOutbox) {
        await recordSyncOutbox(
          db,
          entityType: 'categories',
          entityId: id,
          operation: 'DELETE',
          payload: {'id': id, 'deleted_at': ts, 'updated_at': ts},
        );
      }
    });
  }
}
