import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

/// Faithful in-memory simulator of Cloudflare Workers + D1 (`backend/src/sync.ts`)
/// for multi-device Flutter sync & concurrency tests.
class FakeCloudSyncServer {
  static const List<String> syncedTables = [
    'app_settings',
    'categories',
    'units',
    'payment_methods',
    'products',
    'product_variants',
    'product_wholesales',
    'product_options',
    'customers',
    'discounts',
    'discount_products',
    'transactions',
    'transaction_items',
    'transaction_payments',
    'stock_movements',
  ];

  static const Set<String> _lwwTables = {
    'app_settings',
    'categories',
    'units',
    'payment_methods',
    'products',
    'product_variants',
    'product_wholesales',
    'product_options',
    'customers',
    'discounts',
    'discount_products',
  };

  final Map<String, ({String storeId, String deviceId})> _tokens = {};
  final Map<String, String> _processedOps = {}; // opId -> storeId
  final Map<String, Map<String, Map<String, Object?>>> _tables = {
    for (final t in syncedTables) t: <String, Map<String, Object?>>{},
  };

  int _lastServerTs = 0;
  int _nextServerTimestamp() {
    final now = DateTime.now().millisecondsSinceEpoch;
    _lastServerTs = now > _lastServerTs ? now : _lastServerTs + 1;
    return _lastServerTs;
  }

  void registerToken(
    String token, {
    required String storeId,
    required String deviceId,
  }) {
    _tokens[token] = (storeId: storeId, deviceId: deviceId);
  }

  void revokeToken(String token) {
    _tokens.remove(token);
  }

  List<Map<String, Object?>> rowsFor(String table, {String? storeId}) {
    final all = _tables[table]?.values ?? const Iterable.empty();
    if (storeId == null) return all.toList(growable: false);
    return all
        .where((row) => row['store_id'] == storeId)
        .toList(growable: false);
  }

  MockClient createHttpClient() {
    return MockClient((request) async {
      final authHeader = request.headers['Authorization'] ?? '';
      final match = RegExp(r'^Bearer\s+(.+)$', caseSensitive: false)
          .firstMatch(authHeader.trim());
      final token = match?.group(1)?.trim();
      final auth = token != null ? _tokens[token] : null;
      if (auth == null) {
        return _json({
          'error': 'UNAUTHORIZED',
          'message': 'Token sesi tidak valid atau sudah kedaluwarsa.',
        }, status: 401);
      }

      if (request.method == 'POST' && request.url.path == '/sync/push') {
        final decoded = jsonDecode(request.body) as Map;
        final ops = decoded['ops'] as List;
        return _json(_handlePush(auth, ops));
      }
      if (request.method == 'GET' && request.url.path == '/sync/pull') {
        final since = int.tryParse(request.url.queryParameters['since'] ?? '0') ?? 0;
        final limit = int.tryParse(request.url.queryParameters['limit'] ?? '500') ?? 500;
        final cursor = request.url.queryParameters['cursor'];
        return _json(_handlePull(auth, since: since, limit: limit, cursor: cursor));
      }
      return _json({'error': 'NOT_FOUND'}, status: 404);
    });
  }

  Map<String, Object?> _handlePush(
    ({String storeId, String deviceId}) auth,
    List<dynamic> ops,
  ) {
    final serverTime = _nextServerTimestamp();
    final results = <Map<String, Object?>>[];
    var applied = 0;
    var skipped = 0;
    var duplicates = 0;
    var rejected = 0;

    for (final raw in ops) {
      final op = Map<String, Object?>.from(raw as Map);
      final opId = (op['opId'] as String?)?.trim() ?? '';
      final entityType = (op['entityType'] as String?)?.trim() ?? '';
      final entityId = (op['entityId'] as String?)?.trim() ?? '';
      final operation = ((op['operation'] as String?) ?? '').trim().toUpperCase();
      final rawPayload = op['payload'];
      if (opId.isEmpty ||
          !_tables.containsKey(entityType) ||
          entityId.isEmpty ||
          rawPayload is! Map) {
        rejected += 1;
        results.add({'opId': opId, 'status': 'rejected', 'reason': 'INVALID_OP'});
        continue;
      }

      final existingOpStore = _processedOps[opId];
      if (existingOpStore != null) {
        if (existingOpStore == auth.storeId) {
          duplicates += 1;
          results.add({'opId': opId, 'status': 'duplicate'});
        } else {
          rejected += 1;
          results.add({
            'opId': opId,
            'status': 'rejected',
            'reason': 'OP_ID_CONFLICT',
          });
        }
        continue;
      }

      final payload = Map<String, Object?>.from(rawPayload);
      final clientUpdatedAt = op['clientUpdatedAt'];
      final incomingUpdatedAt = _toInt(
        payload['updated_at'] ?? clientUpdatedAt,
        serverTime,
      );
      final outcome = _applyOp(
        auth,
        entityType: entityType,
        entityId: entityId,
        operation: operation,
        payload: payload,
        incomingUpdatedAt: incomingUpdatedAt,
        serverTime: serverTime,
      );

      final status = outcome.status;
      if (outcome.shouldRecord) {
        _processedOps[opId] = auth.storeId;
      }
      if (status == 'applied') {
        applied += 1;
      } else if (status == 'skipped') {
        skipped += 1;
      } else {
        rejected += 1;
      }
      results.add({
        'opId': opId,
        'status': status,
        if (outcome.reason != null) 'reason': outcome.reason,
      });
    }

    return {
      'serverTime': serverTime,
      'applied': applied,
      'skipped': skipped,
      'duplicates': duplicates,
      'rejected': rejected,
      'results': results,
    };
  }

  ({String status, String? reason, bool shouldRecord}) _applyOp(
    ({String storeId, String deviceId}) auth, {
    required String entityType,
    required String entityId,
    required String operation,
    required Map<String, Object?> payload,
    required int incomingUpdatedAt,
    required int serverTime,
  }) {
    final table = _tables[entityType]!;
    final deviceId = _toNonEmptyString(payload['device_id'], auth.deviceId);

    if (entityType == 'app_settings') {
      final key = _toNonEmptyString(payload['key'], entityId);
      final storageKey = '${auth.storeId}:$key';
      final existing = table[storageKey];
      if (existing != null && incomingUpdatedAt < _toInt(existing['updated_at'])) {
        return (status: 'skipped', reason: 'STALE_LWW', shouldRecord: true);
      }
      if (operation == 'DELETE') {
        if (existing == null) {
          return (status: 'skipped', reason: 'NOT_FOUND', shouldRecord: true);
        }
        existing['deleted_at'] = _toNullableInt(payload['deleted_at']) ?? incomingUpdatedAt;
        existing['updated_at'] = incomingUpdatedAt;
        existing['server_updated_at'] = serverTime;
        existing['device_id'] = deviceId;
        return (status: 'applied', reason: null, shouldRecord: true);
      }
      table[storageKey] = {
        'store_id': auth.storeId,
        'key': key,
        'value': _toString(payload['value']),
        'updated_at': incomingUpdatedAt,
        'server_updated_at': serverTime,
        'deleted_at': _toNullableInt(payload['deleted_at']),
        'device_id': deviceId,
      };
      return (status: 'applied', reason: null, shouldRecord: true);
    }

    if (entityType == 'transactions') {
      final existing = table[entityId];
      if (existing != null && existing['store_id'] != auth.storeId) {
        return (status: 'rejected', reason: 'FORBIDDEN_ENTITY', shouldRecord: false);
      }
      if (operation == 'CANCEL') {
        if (existing == null) {
          return (status: 'rejected', reason: 'NOT_FOUND', shouldRecord: false);
        }
        if (incomingUpdatedAt < _toInt(existing['updated_at'])) {
          return (status: 'skipped', reason: 'STALE_LWW', shouldRecord: true);
        }
        existing['status'] = 'DIBATALKAN';
        if (payload['note'] is String) existing['note'] = payload['note'];
        existing['updated_at'] = incomingUpdatedAt;
        existing['server_updated_at'] = serverTime;
        existing['device_id'] = deviceId;
        return (status: 'applied', reason: null, shouldRecord: true);
      }
      if (operation == 'UPDATE_NOTE') {
        if (existing == null) {
          return (status: 'rejected', reason: 'NOT_FOUND', shouldRecord: false);
        }
        if (incomingUpdatedAt < _toInt(existing['updated_at'])) {
          return (status: 'skipped', reason: 'STALE_LWW', shouldRecord: true);
        }
        existing['note'] = _toString(payload['note']);
        existing['updated_at'] = incomingUpdatedAt;
        existing['server_updated_at'] = serverTime;
        existing['device_id'] = deviceId;
        return (status: 'applied', reason: null, shouldRecord: true);
      }
      if (operation == 'INSERT' && existing != null) {
        return (status: 'skipped', reason: 'ALREADY_EXISTS', shouldRecord: true);
      }
      if (existing != null) {
        if (incomingUpdatedAt < _toInt(existing['updated_at'])) {
          return (status: 'skipped', reason: 'STALE_LWW', shouldRecord: true);
        }
        existing['status'] = _toNonEmptyString(payload['status'], _toString(existing['status']));
        existing['paid'] = payload['paid'] != null ? _toDouble(payload['paid']) : existing['paid'];
        existing['change_amount'] = _toDouble(payload['change_amount'], 0);
        if (payload['note'] is String) existing['note'] = payload['note'];
        existing['updated_at'] = incomingUpdatedAt;
        existing['server_updated_at'] = serverTime;
        existing['deleted_at'] = _toNullableInt(payload['deleted_at']);
        existing['device_id'] = deviceId;
        return (status: 'applied', reason: null, shouldRecord: true);
      }
      final total = _toDouble(payload['total']);
      final paid = _toDouble(payload['paid']);
      table[entityId] = {
        ...payload,
        'id': entityId,
        'store_id': auth.storeId,
        'total': total,
        'paid': paid,
        'print_note': _toBoolInt(payload['print_note'], 1),
        'created_at': _toInt(payload['created_at'], incomingUpdatedAt),
        'updated_at': incomingUpdatedAt,
        'server_updated_at': serverTime,
        'deleted_at': _toNullableInt(payload['deleted_at']),
        'device_id': deviceId,
      };
      return (status: 'applied', reason: null, shouldRecord: true);
    }

    if (entityType == 'transaction_items') {
      final existing = table[entityId];
      if (existing != null) {
        return existing['store_id'] == auth.storeId
            ? (status: 'skipped', reason: 'ALREADY_EXISTS', shouldRecord: true)
            : (status: 'rejected', reason: 'FORBIDDEN_ENTITY', shouldRecord: false);
      }
      final trxId = _toString(payload['transaction_id']);
      final parent = _tables['transactions']![trxId];
      if (parent == null || parent['store_id'] != auth.storeId) {
        return (status: 'rejected', reason: 'PARENT_NOT_FOUND', shouldRecord: false);
      }
      table[entityId] = {
        ...payload,
        'id': entityId,
        'store_id': auth.storeId,
        'server_updated_at': serverTime,
      };
      return (status: 'applied', reason: null, shouldRecord: true);
    }

    if (entityType == 'transaction_payments') {
      final existing = table[entityId];
      if (existing != null) {
        return existing['store_id'] == auth.storeId
            ? (status: 'skipped', reason: 'ALREADY_EXISTS', shouldRecord: true)
            : (status: 'rejected', reason: 'FORBIDDEN_ENTITY', shouldRecord: false);
      }
      final trxId = _toString(payload['transaction_id']);
      final parent = _tables['transactions']![trxId];
      if (parent == null || parent['store_id'] != auth.storeId) {
        return (status: 'rejected', reason: 'PARENT_NOT_FOUND', shouldRecord: false);
      }
      final paidAt = _toInt(payload['paid_at'], serverTime);
      table[entityId] = {
        ...payload,
        'id': entityId,
        'store_id': auth.storeId,
        'amount': _toDouble(payload['amount']),
        'paid_at': paidAt,
        'server_updated_at': serverTime,
        'device_id': deviceId,
      };
      // Recompute parent transaction paid/status just like backend/src/sync.ts.
      final totalPaid = table.values
          .where((p) => p['store_id'] == auth.storeId && p['transaction_id'] == trxId)
          .fold<double>(0, (sum, p) => sum + _toDouble(p['amount']));
      if (totalPaid > _toDouble(parent['paid'])) {
        final parentTotal = _toDouble(parent['total']);
        parent['paid'] = totalPaid;
        parent['change_amount'] = (totalPaid - parentTotal).clamp(0, double.infinity);
        if (parent['status'] != 'DIBATALKAN') {
          parent['status'] = totalPaid >= parentTotal ? 'LUNAS' : 'BELUM LUNAS';
        }
        final currentUpd = _toInt(parent['updated_at']);
        parent['updated_at'] = paidAt > currentUpd ? paidAt : currentUpd;
        parent['server_updated_at'] = serverTime;
      }
      return (status: 'applied', reason: null, shouldRecord: true);
    }

    if (entityType == 'stock_movements') {
      final existing = table[entityId];
      if (existing != null) {
        return existing['store_id'] == auth.storeId
            ? (status: 'skipped', reason: 'ALREADY_EXISTS', shouldRecord: true)
            : (status: 'rejected', reason: 'FORBIDDEN_ENTITY', shouldRecord: false);
      }
      final productId = _toString(payload['product_id']);
      final variantId = payload['variant_id'] is String && (payload['variant_id'] as String).isNotEmpty
          ? payload['variant_id'] as String
          : null;
      final product = _tables['products']![productId];
      if (product == null || product['store_id'] != auth.storeId) {
        return (status: 'rejected', reason: 'PARENT_NOT_FOUND', shouldRecord: false);
      }
      Map<String, Object?>? variant;
      if (variantId != null) {
        variant = _tables['product_variants']![variantId];
        if (variant == null ||
            variant['store_id'] != auth.storeId ||
            variant['parent_product_id'] != productId) {
          return (status: 'rejected', reason: 'PARENT_NOT_FOUND', shouldRecord: false);
        }
      }
      final delta = _toDouble(payload['delta']);
      table[entityId] = {
        ...payload,
        'id': entityId,
        'store_id': auth.storeId,
        'delta': delta,
        'created_at': _toInt(payload['created_at'], serverTime),
        'server_updated_at': serverTime,
        'device_id': deviceId,
      };
      // Match D1: bump server_updated_at WITHOUT bumping updated_at!
      if (variant != null) {
        variant['stock'] = _toDouble(variant['stock']) + delta;
        variant['server_updated_at'] = serverTime;
      } else {
        product['stock'] = _toDouble(product['stock']) + delta;
        product['server_updated_at'] = serverTime;
      }
      return (status: 'applied', reason: null, shouldRecord: true);
    }

    if (!_lwwTables.contains(entityType)) {
      return (status: 'rejected', reason: 'INVALID_OP', shouldRecord: false);
    }

    // Standard id-keyed LWW tables.
    final existing = table[entityId];
    if (existing != null && existing['store_id'] != auth.storeId) {
      return (status: 'rejected', reason: 'FORBIDDEN_ENTITY', shouldRecord: false);
    }
    if (existing != null && incomingUpdatedAt < _toInt(existing['updated_at'])) {
      return (status: 'skipped', reason: 'STALE_LWW', shouldRecord: true);
    }

    if (operation == 'DELETE') {
      if (existing == null) {
        return (status: 'skipped', reason: 'NOT_FOUND', shouldRecord: true);
      }
      existing['deleted_at'] = _toNullableInt(payload['deleted_at']) ?? incomingUpdatedAt;
      existing['updated_at'] = incomingUpdatedAt;
      existing['server_updated_at'] = serverTime;
      existing['device_id'] = deviceId;
      return (status: 'applied', reason: null, shouldRecord: true);
    }

    if (operation == 'REORDER' && entityType == 'categories') {
      if (existing == null) {
        return (status: 'skipped', reason: 'NOT_FOUND', shouldRecord: true);
      }
      existing['sort_order'] = _toInt(payload['sort_order']);
      existing['updated_at'] = incomingUpdatedAt;
      existing['server_updated_at'] = serverTime;
      existing['device_id'] = deviceId;
      return (status: 'applied', reason: null, shouldRecord: true);
    }

    if (entityType == 'product_variants') {
      final parentId = _toString(payload['parent_product_id']);
      final parent = _tables['products']![parentId];
      if (parent == null || parent['store_id'] != auth.storeId) {
        return (status: 'rejected', reason: 'PARENT_NOT_FOUND', shouldRecord: false);
      }
    } else if (entityType == 'product_options') {
      final parentId = _toString(payload['product_id']);
      final parent = _tables['products']![parentId];
      if (parent == null || parent['store_id'] != auth.storeId) {
        return (status: 'rejected', reason: 'PARENT_NOT_FOUND', shouldRecord: false);
      }
    }

    // Never overwrite `stock` on existing products or product_variants!
    final preservedStock =
        (entityType == 'products' || entityType == 'product_variants') &&
                existing != null
            ? existing['stock']
            : payload['stock'];

    final normalized = <String, Object?>{
      ...payload,
      'id': entityId,
      'store_id': auth.storeId,
      'updated_at': incomingUpdatedAt,
      'server_updated_at': serverTime,
      'deleted_at': _toNullableInt(payload['deleted_at']),
      'device_id': deviceId,
    };
    if (entityType == 'products' || entityType == 'product_variants') {
      normalized['stock'] = _toDouble(preservedStock);
      if (entityType == 'products') {
        normalized['is_featured'] = _toBoolInt(payload['is_featured'], 0);
        normalized['has_variants'] = _toBoolInt(payload['has_variants'], 0);
        normalized['wholesale_enabled'] = _toBoolInt(payload['wholesale_enabled'], 0);
      }
      normalized['unlimited'] = _toBoolInt(payload['unlimited'], 1);
    } else if (entityType == 'units') {
      normalized['is_fraction'] = _toBoolInt(payload['is_fraction'], 0);
    } else if (entityType == 'payment_methods') {
      normalized['is_default'] = _toBoolInt(payload['is_default'], 0);
    } else if (entityType == 'discounts') {
      normalized['is_percent'] = _toBoolInt(payload['is_percent'], 0);
      normalized['restrict_to_products'] = _toBoolInt(payload['restrict_to_products'], 0);
    }

    table[entityId] = normalized;
    return (status: 'applied', reason: null, shouldRecord: true);
  }

  Map<String, Object?> _handlePull(
    ({String storeId, String deviceId}) auth, {
    required int since,
    required int limit,
    String? cursor,
  }) {
    final decodedCursor = cursor != null && cursor.isNotEmpty
        ? Map<String, Object?>.from(
            jsonDecode(utf8.decode(base64Url.decode(base64Url.normalize(cursor))))
                as Map,
          )
        : null;
    final startIdx = decodedCursor != null ? _toInt(decodedCursor['t']) : 0;
    final cursorTs = decodedCursor != null ? _toInt(decodedCursor['s']) : 0;
    final cursorKey = decodedCursor != null ? _toString(decodedCursor['k']) : '';
    var maxSeen = decodedCursor != null ? _toInt(decodedCursor['max'], since) : since;

    final collected = <({int t, String entityType, String entityId, int s, Map<String, Object?> data})>[];
    for (var i = startIdx; i < syncedTables.length; i++) {
      final tableName = syncedTables[i];
      final rows = _tables[tableName]!.values
          .where((row) => row['store_id'] == auth.storeId)
          .map((row) {
            final pk = tableName == 'app_settings'
                ? _toString(row['key'])
                : _toString(row['id']);
            return (pk: pk, s: _toInt(row['server_updated_at']), row: row);
          })
          .where((entry) {
            if (decodedCursor != null && i == startIdx) {
              return (entry.s == cursorTs && entry.pk.compareTo(cursorKey) > 0) ||
                  entry.s > cursorTs;
            }
            return entry.s > since;
          })
          .toList()
        ..sort((a, b) {
          final byTs = a.s.compareTo(b.s);
          return byTs != 0 ? byTs : a.pk.compareTo(b.pk);
        });

      for (final entry in rows) {
        if (collected.length >= limit + 1) break;
        final data = Map<String, Object?>.from(entry.row)
          ..remove('store_id')
          ..remove('server_updated_at');
        collected.add((
          t: i,
          entityType: tableName,
          entityId: entry.pk,
          s: entry.s,
          data: data,
        ));
      }
      if (collected.length >= limit + 1) break;
    }

    final hasMore = collected.length > limit;
    final page = hasMore ? collected.sublist(0, limit) : collected;
    for (final item in page) {
      if (item.s > maxSeen) maxSeen = item.s;
    }

    String? nextCursor;
    int? nextSince;
    if (hasMore && page.isNotEmpty) {
      final last = page.last;
      nextCursor = base64Url
          .encode(utf8.encode(jsonEncode({
            't': last.t,
            's': last.s,
            'k': last.entityId,
            'max': maxSeen,
          })))
          .replaceAll('=', '');
    } else {
      nextSince = maxSeen > since ? maxSeen : since;
    }

    return {
      'changes': [
        for (final item in page)
          {
            'entityType': item.entityType,
            'entityId': item.entityId,
            'serverUpdatedAt': item.s,
            'deleted': item.data['deleted_at'] != null,
            'data': item.data,
          },
      ],
      'hasMore': hasMore,
      'nextCursor': nextCursor,
      'nextSince': nextSince,
      'serverTime': _nextServerTimestamp(),
    };
  }

  http.Response _json(Map<String, Object?> body, {int status = 200}) {
    return http.Response(
      jsonEncode(body),
      status,
      headers: {'content-type': 'application/json; charset=utf-8'},
    );
  }
}

String _toString(Object? value, [String fallback = '']) {
  if (value is String) return value;
  if (value is num || value is bool) return value.toString();
  return fallback;
}

String _toNonEmptyString(Object? value, String fallback) {
  final s = _toString(value).trim();
  return s.isEmpty ? fallback : s;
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

double _toDouble(Object? value, [double fallback = 0]) {
  if (value is double) return value;
  if (value is num) return value.toDouble();
  if (value is String) return double.tryParse(value) ?? fallback;
  return fallback;
}

int _toBoolInt(Object? value, int fallback) {
  if (value is bool) return value ? 1 : 0;
  if (value is num) return value != 0 ? 1 : 0;
  if (value is String) {
    final normalized = value.trim().toLowerCase();
    if (normalized == 'true' || normalized == '1' || normalized == 'yes') return 1;
    if (normalized == 'false' || normalized == '0' || normalized == 'no') return 0;
  }
  return fallback;
}
