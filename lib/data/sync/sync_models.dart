/// High-level sync status shown in UI badges.
enum SyncDisplayStatus {
  notSignedIn,
  offline,
  syncing,
  pending,
  synced,
  error,
}

/// Single operation submitted in `POST /sync/push`.
class SyncPushOp {
  const SyncPushOp({
    required this.opId,
    required this.entityType,
    required this.entityId,
    required this.operation,
    required this.payload,
    this.clientUpdatedAt,
  });

  final String opId;
  final String entityType;
  final String entityId;
  final String operation;
  final Map<String, Object?> payload;
  final int? clientUpdatedAt;

  Map<String, Object?> toJson() => {
    'opId': opId,
    'entityType': entityType,
    'entityId': entityId,
    'operation': operation,
    'payload': payload,
    if (clientUpdatedAt != null) 'clientUpdatedAt': clientUpdatedAt,
  };
}

class SyncPushOpResult {
  const SyncPushOpResult({
    required this.opId,
    required this.status,
    this.reason,
  });

  factory SyncPushOpResult.fromJson(Map<String, dynamic> json) {
    return SyncPushOpResult(
      opId: _asString(json['opId']),
      status: _asString(json['status']),
      reason: json['reason'] is String ? json['reason'] as String : null,
    );
  }

  final String opId;
  final String status;
  final String? reason;

  bool get isComplete =>
      status == 'applied' || status == 'duplicate' || status == 'skipped';
}

class SyncPushResponse {
  const SyncPushResponse({
    required this.serverTime,
    required this.applied,
    required this.skipped,
    required this.duplicates,
    required this.rejected,
    required this.results,
  });

  factory SyncPushResponse.fromJson(Map<String, dynamic> json) {
    final rawResults = json['results'];
    return SyncPushResponse(
      serverTime: _asInt(json['serverTime']),
      applied: _asInt(json['applied']),
      skipped: _asInt(json['skipped']),
      duplicates: _asInt(json['duplicates']),
      rejected: _asInt(json['rejected']),
      results: rawResults is List
          ? rawResults
                .whereType<Map>()
                .map(
                  (item) => SyncPushOpResult.fromJson(
                    Map<String, dynamic>.from(item),
                  ),
                )
                .toList(growable: false)
          : const [],
    );
  }

  final int serverTime;
  final int applied;
  final int skipped;
  final int duplicates;
  final int rejected;
  final List<SyncPushOpResult> results;
}

class SyncPullChange {
  const SyncPullChange({
    required this.entityType,
    required this.entityId,
    required this.serverUpdatedAt,
    required this.deleted,
    required this.data,
  });

  factory SyncPullChange.fromJson(Map<String, dynamic> json) {
    final rawData = json['data'];
    return SyncPullChange(
      entityType: _asString(json['entityType']),
      entityId: _asString(json['entityId']),
      serverUpdatedAt: _asInt(json['serverUpdatedAt']),
      deleted: json['deleted'] == true,
      data: rawData is Map ? Map<String, dynamic>.from(rawData) : const {},
    );
  }

  final String entityType;
  final String entityId;
  final int serverUpdatedAt;
  final bool deleted;
  final Map<String, dynamic> data;
}

class SyncPullResponse {
  const SyncPullResponse({
    required this.changes,
    required this.hasMore,
    required this.nextCursor,
    required this.nextSince,
    required this.serverTime,
  });

  factory SyncPullResponse.fromJson(Map<String, dynamic> json) {
    final rawChanges = json['changes'];
    return SyncPullResponse(
      changes: rawChanges is List
          ? rawChanges
                .whereType<Map>()
                .map(
                  (item) => SyncPullChange.fromJson(
                    Map<String, dynamic>.from(item),
                  ),
                )
                .toList(growable: false)
          : const [],
      hasMore: json['hasMore'] == true,
      nextCursor: json['nextCursor'] is String
          ? json['nextCursor'] as String
          : null,
      nextSince: _asNullableInt(json['nextSince']),
      serverTime: _asInt(json['serverTime']),
    );
  }

  final List<SyncPullChange> changes;
  final bool hasMore;
  final String? nextCursor;
  final int? nextSince;
  final int serverTime;
}

class SyncRunResult {
  const SyncRunResult({
    required this.success,
    this.pushedCount = 0,
    this.pulledCount = 0,
    this.errorMessage,
  });

  final bool success;
  final int pushedCount;
  final int pulledCount;
  final String? errorMessage;
}

String _asString(Object? value) => value is String ? value : '';

int _asInt(Object? value) {
  if (value is int) return value;
  if (value is num) return value.round();
  if (value is String) return int.tryParse(value) ?? 0;
  return 0;
}

int? _asNullableInt(Object? value) {
  if (value == null) return null;
  if (value is int) return value;
  if (value is num) return value.round();
  if (value is String) return int.tryParse(value);
  return null;
}
