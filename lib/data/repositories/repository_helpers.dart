import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../local/app_database.dart';

const Uuid _uuid = Uuid();

String newId() => _uuid.v4();

int nowMs() => DateTime.now().millisecondsSinceEpoch;

/// Records a local mutation into `sync_outbox` for future Cloudflare D1 sync.
Future<void> recordSyncOutbox(
  AppDatabase db, {
  required String entityType,
  required String entityId,
  required String operation,
  required Map<String, Object?> payload,
}) {
  final ts = nowMs();
  return db.into(db.syncOutbox).insert(
        SyncOutboxCompanion.insert(
          id: newId(),
          entityType: entityType,
          entityId: entityId,
          operation: operation,
          payloadJson: jsonEncode(payload),
          status: const Value('PENDING'),
          createdAt: ts,
          updatedAt: ts,
        ),
      );
}
