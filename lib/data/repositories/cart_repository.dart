import 'dart:convert';

import 'package:drift/drift.dart';

import '../../models.dart';
import '../local/app_database.dart';

class CartRepository {
  CartRepository(this.db);

  final AppDatabase db;

  static const String currentCartId = 'current';

  String _encodeItems(List<CartItem> items) {
    final list = items
        .map(
          (item) => {
            'product_id': item.product.id,
            'name': item.product.name,
            'sku': item.product.sku,
            'category': item.product.category,
            'price': item.product.price,
            'cost_price': item.product.costPrice,
            'unit': item.product.unit,
            'qty': item.qty,
          },
        )
        .toList();
    return jsonEncode(list);
  }

  List<CartItem> _decodeItems(String rawJson) {
    final decoded = jsonDecode(rawJson);
    if (decoded is! List) return [];
    final items = <CartItem>[];
    for (final entry in decoded) {
      if (entry is! Map<String, dynamic>) continue;
      items.add(
        CartItem(
          product: Product(
            id: (entry['product_id'] ?? '') as String,
            name: (entry['name'] ?? '') as String,
            sku: (entry['sku'] ?? '') as String,
            category: (entry['category'] ?? 'Tanpa Kategori') as String,
            price: (entry['price'] as num?)?.round() ?? 0,
            costPrice: (entry['cost_price'] as num?)?.round() ?? 0,
            unit: (entry['unit'] ?? 'pcs') as String,
          ),
          qty: (entry['qty'] as num?)?.round() ?? 1,
        ),
      );
    }
    return items;
  }

  ActiveCartRecord _toDomain(ActiveCartRow row) => ActiveCartRecord(
        id: row.id,
        label: row.label,
        items: _decodeItems(row.itemsJson),
        customerId: row.customerId,
        customerName: row.customerName,
        note: row.note,
        isDraft: row.isDraft,
        updatedAt: DateTime.fromMillisecondsSinceEpoch(row.updatedAt),
      );

  Future<List<ActiveCartRecord>> getAll({bool? isDraft}) async {
    final stmt = db.select(db.activeCarts);
    if (isDraft != null) {
      stmt.where((t) => t.isDraft.equals(isDraft));
    }
    stmt.orderBy([(t) => OrderingTerm.desc(t.updatedAt)]);
    final rows = await stmt.get();
    return rows.map(_toDomain).toList();
  }

  Future<ActiveCartRecord?> getCurrentCart() async {
    final row = await (db.select(db.activeCarts)
          ..where((t) => t.id.equals(currentCartId)))
        .getSingleOrNull();
    return row == null ? null : _toDomain(row);
  }

  Future<void> saveCart(ActiveCartRecord cart) async {
    await db.into(db.activeCarts).insertOnConflictUpdate(
          ActiveCartsCompanion.insert(
            id: cart.id,
            label: Value(cart.label),
            itemsJson: Value(_encodeItems(cart.items)),
            customerId: Value(cart.customerId),
            customerName: Value(cart.customerName),
            note: Value(cart.note),
            isDraft: Value(cart.isDraft),
            updatedAt: cart.updatedAt.millisecondsSinceEpoch,
          ),
        );
  }

  Future<void> deleteCart(String id) async {
    await (db.delete(db.activeCarts)..where((t) => t.id.equals(id))).go();
  }

  Future<void> clearCurrentCart() => deleteCart(currentCartId);
}
