import 'package:drift/drift.dart';

import '../../models.dart';
import '../local/app_database.dart';
import 'repository_helpers.dart';

class CustomerRepository {
  CustomerRepository(this.db);

  final AppDatabase db;

  Customer _toDomain(CustomerRow row) => Customer(
        id: row.id,
        name: row.name,
        phone: row.phone,
        barcode: row.barcode,
        email: row.email,
        address: row.address,
      );

  Future<List<Customer>> getAll({String? query}) async {
    final stmt = db.select(db.customers)..where((t) => t.deletedAt.isNull());
    final q = query?.trim() ?? '';
    if (q.isNotEmpty) {
      final like = '%$q%';
      stmt.where(
        (t) => t.name.like(like) | t.phone.like(like) | t.email.like(like),
      );
    }
    stmt.orderBy([(t) => OrderingTerm.asc(t.name)]);
    final rows = await stmt.get();
    return rows.map(_toDomain).toList();
  }

  Future<Customer?> getById(String id) async {
    final row = await (db.select(db.customers)
          ..where((t) => t.id.equals(id) & t.deletedAt.isNull()))
        .getSingleOrNull();
    return row == null ? null : _toDomain(row);
  }

  Future<Customer?> findByBarcode(String barcode) async {
    final trimmed = barcode.trim();
    if (trimmed.isEmpty) return null;
    final row = await (db.select(db.customers)
          ..where((t) => t.barcode.equals(trimmed) & t.deletedAt.isNull()))
        .getSingleOrNull();
    return row == null ? null : _toDomain(row);
  }

  Future<void> upsert(Customer customer, {bool recordOutbox = true}) async {
    final ts = nowMs();
    await db.transaction(() async {
      await db.into(db.customers).insertOnConflictUpdate(
            CustomersCompanion.insert(
              id: customer.id,
              name: customer.name.trim(),
              phone: Value(customer.phone.trim()),
              barcode: Value(customer.barcode.trim()),
              email: Value(customer.email.trim()),
              address: Value(customer.address.trim()),
              updatedAt: ts,
              deletedAt: const Value(null),
            ),
          );
      if (recordOutbox) {
        await recordSyncOutbox(
          db,
          entityType: 'customers',
          entityId: customer.id,
          operation: 'UPSERT',
          payload: {
            'id': customer.id,
            'name': customer.name.trim(),
            'phone': customer.phone.trim(),
            'barcode': customer.barcode.trim(),
            'email': customer.email.trim(),
            'address': customer.address.trim(),
            'updated_at': ts,
          },
        );
      }
    });
  }

  Future<void> upsertBatch(
    List<Customer> customers, {
    bool recordOutbox = false,
  }) async {
    if (customers.isEmpty) return;
    final ts = nowMs();
    await db.transaction(() async {
      await db.batch((batch) {
        for (final c in customers) {
          batch.insert(
            db.customers,
            CustomersCompanion.insert(
              id: c.id,
              name: c.name.trim(),
              phone: Value(c.phone.trim()),
              barcode: Value(c.barcode.trim()),
              email: Value(c.email.trim()),
              address: Value(c.address.trim()),
              updatedAt: ts,
              deletedAt: const Value(null),
            ),
            mode: InsertMode.insertOrReplace,
          );
        }
      });
      if (recordOutbox) {
        for (final c in customers) {
          await recordSyncOutbox(
            db,
            entityType: 'customers',
            entityId: c.id,
            operation: 'UPSERT',
            payload: {
              'id': c.id,
              'name': c.name.trim(),
              'phone': c.phone.trim(),
              'barcode': c.barcode.trim(),
              'email': c.email.trim(),
              'address': c.address.trim(),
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
      await (db.update(db.customers)..where((t) => t.id.equals(id))).write(
        CustomersCompanion(
          deletedAt: Value(ts),
          updatedAt: Value(ts),
        ),
      );
      if (recordOutbox) {
        await recordSyncOutbox(
          db,
          entityType: 'customers',
          entityId: id,
          operation: 'DELETE',
          payload: {'id': id, 'deleted_at': ts, 'updated_at': ts},
        );
      }
    });
  }
}
