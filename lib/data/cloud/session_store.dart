import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Persistence for the serialized cloud session (token + cached store/device).
abstract interface class SessionStore {
  Future<String?> read();
  Future<void> write(String value);
  Future<void> delete();
}

/// In-memory store used by lightweight widget tests and web fallback.
class InMemorySessionStore implements SessionStore {
  InMemorySessionStore([this._value]);

  String? _value;

  @override
  Future<String?> read() async => _value;

  @override
  Future<void> write(String value) async {
    _value = value;
  }

  @override
  Future<void> delete() async {
    _value = null;
  }
}

/// Stores the session token securely via `flutter_secure_storage`
/// (Android Keystore / iOS Keychain).
class SecureSessionStore implements SessionStore {
  const SecureSessionStore({
    this.storage = const FlutterSecureStorage(),
  });

  static const storageKey = 'eco_pos.auth_session_v1';

  final FlutterSecureStorage storage;

  @override
  Future<String?> read() => storage.read(key: storageKey);

  @override
  Future<void> write(String value) =>
      storage.write(key: storageKey, value: value);

  @override
  Future<void> delete() => storage.delete(key: storageKey);
}
