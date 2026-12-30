import '../local/app_database.dart';
import 'repository_helpers.dart';

class SettingsRepository {
  SettingsRepository(this.db);

  final AppDatabase db;

  Future<Map<String, String>> getAll() async {
    final rows = await db.select(db.appSettings).get();
    return {for (final row in rows) row.key: row.value};
  }

  Future<String?> getString(String key) async {
    final row = await (db.select(db.appSettings)
          ..where((t) => t.key.equals(key)))
        .getSingleOrNull();
    return row?.value;
  }

  Future<bool?> getBool(String key) async {
    final value = await getString(key);
    if (value == null) return null;
    if (value == 'true' || value == '1') return true;
    if (value == 'false' || value == '0') return false;
    return null;
  }

  Future<int?> getInt(String key) async {
    final value = await getString(key);
    if (value == null) return null;
    return int.tryParse(value);
  }

  Future<void> setValue(
    String key,
    Object value, {
    bool recordOutbox = true,
  }) async {
    await setValues({key: value}, recordOutbox: recordOutbox);
  }

  Future<void> setValues(
    Map<String, Object> values, {
    bool recordOutbox = true,
  }) async {
    if (values.isEmpty) return;
    final ts = nowMs();
    await db.transaction(() async {
      for (final entry in values.entries) {
        final strValue = entry.value.toString();
        await db.into(db.appSettings).insertOnConflictUpdate(
              AppSettingsCompanion.insert(
                key: entry.key,
                value: strValue,
                updatedAt: ts,
              ),
            );
        if (recordOutbox) {
          await recordSyncOutbox(
            db,
            entityType: 'app_settings',
            entityId: entry.key,
            operation: 'UPSERT',
            payload: {
              'key': entry.key,
              'value': strValue,
              'updated_at': ts,
            },
          );
        }
      }
    });
  }
}
