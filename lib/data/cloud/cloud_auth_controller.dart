import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import 'cloud_auth_api.dart';
import 'cloud_models.dart';
import 'session_store.dart';

/// Detects the current platform label sent to `/auth/*` & `/devices/*`.
String detectCloudPlatform() {
  if (kIsWeb) return 'web';
  switch (defaultTargetPlatform) {
    case TargetPlatform.android:
      return 'android';
    case TargetPlatform.iOS:
      return 'ios';
    case TargetPlatform.windows:
      return 'windows';
    case TargetPlatform.macOS:
      return 'macos';
    case TargetPlatform.linux:
      return 'linux';
    case TargetPlatform.fuchsia:
      return 'fuchsia';
  }
}

/// Holds the cloud account session, paired devices, and pairing code state.
///
/// The token is persisted by [sessionStore] (secure storage in production)
/// and restored on startup so the cashier stays signed in across restarts.
class CloudAuthController extends ChangeNotifier {
  CloudAuthController({
    CloudAuthApi? api,
    SessionStore? sessionStore,
  }) : _api = api ?? CloudAuthApi(),
       _sessionStore = sessionStore ?? InMemorySessionStore();

  final CloudAuthApi _api;
  final SessionStore _sessionStore;

  CloudSession? _session;
  List<CloudDevice> _devices = const [];
  PairingCodeInfo? _pairingCode;
  bool _initialized = false;
  bool _busy = false;
  bool _disposed = false;
  String? _errorMessage;

  CloudSession? get session => _session;
  CloudStore? get store => _session?.store;
  CloudDevice? get currentDevice => _session?.device;
  bool get isSignedIn => _session != null;
  bool get isInitialized => _initialized;
  bool get isBusy => _busy;
  String? get errorMessage => _errorMessage;
  PairingCodeInfo? get pairingCode => _pairingCode;
  List<CloudDevice> get devices => List.unmodifiable(_devices);
  String get baseUrl => _api.baseUrl;

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  void clearError() {
    if (_errorMessage == null) return;
    _errorMessage = null;
    _notify();
  }

  void clearPairingCode() {
    if (_pairingCode == null) return;
    _pairingCode = null;
    _notify();
  }

  /// Reads the cached session from secure storage, then refreshes it from the
  /// server when online. Keeps the cached session if the network is offline,
  /// but clears it if the server reports the token/device was revoked.
  Future<void> restoreSession() async {
    if (_initialized) return;
    try {
      final raw = await _sessionStore.read();
      if (raw != null && raw.isNotEmpty) {
        try {
          final decoded = jsonDecode(raw);
          if (decoded is Map) {
            _session = CloudSession.fromJson(
              Map<String, dynamic>.from(decoded),
            );
            _notify();
          }
        } catch (_) {
          await _sessionStore.delete();
        }
      }

      final cached = _session;
      if (cached != null) {
        try {
          final profile = await _api.me(cached.token);
          _session = cached.copyWith(
            store: profile.store,
            device: profile.device,
          );
          await _persistSession();
          await _loadDevices();
        } on CloudApiException catch (error) {
          if (error.isUnauthorized) {
            await _clearSession(notify: false);
          }
          // Network errors keep the cached session usable offline.
        }
      }
    } finally {
      _initialized = true;
      _notify();
    }
  }

  Future<bool> register({
    required String storeName,
    required String email,
    required String password,
    required String deviceName,
    String? platform,
  }) {
    return _perform(() async {
      final session = await _api.register(
        storeName: storeName,
        email: email,
        password: password,
        deviceName: deviceName,
        platform: platform ?? detectCloudPlatform(),
      );
      await _setSession(session);
      await _loadDevices();
    });
  }

  Future<bool> login({
    required String email,
    required String password,
    required String deviceName,
    String? platform,
  }) {
    return _perform(() async {
      final session = await _api.login(
        email: email,
        password: password,
        deviceName: deviceName,
        platform: platform ?? detectCloudPlatform(),
      );
      await _setSession(session);
      await _loadDevices();
    });
  }

  Future<bool> pairDevice({
    required String code,
    required String deviceName,
    String? platform,
  }) {
    return _perform(() async {
      final session = await _api.pairDevice(
        code: code,
        deviceName: deviceName,
        platform: platform ?? detectCloudPlatform(),
      );
      await _setSession(session);
      await _loadDevices();
    });
  }

  Future<bool> refreshDevices() {
    return _perform(_loadDevices);
  }

  Future<bool> createPairingCode({int expiresInMinutes = 10}) {
    return _perform(() async {
      final token = _requireToken();
      _pairingCode = await _api.createPairingCode(
        token,
        expiresInMinutes: expiresInMinutes,
      );
    });
  }

  Future<bool> revokeDevice(String deviceId) {
    return _perform(() async {
      final token = _requireToken();
      if (_session?.device.id == deviceId) {
        // Revoking this device invalidates the current token immediately.
        await _api.revokeDevice(token, deviceId);
        await _clearSession(notify: false);
        return;
      }
      final revoked = await _api.revokeDevice(token, deviceId);
      _devices = [
        for (final device in _devices)
          if (device.id == deviceId) revoked else device,
      ];
    });
  }

  Future<void> logout() async {
    final token = _session?.token;
    if (token != null) {
      try {
        await _api.logout(token);
      } on CloudApiException {
        // Logout locally even when offline so the device can be switched.
      }
    }
    _errorMessage = null;
    await _clearSession(notify: true);
  }

  /// Clears a revoked/expired session reported by background API calls (e.g.
  /// `401` during sync) so the UI prompts the user to sign in again.
  Future<void> handleUnauthorized() async {
    if (_session == null) return;
    _errorMessage = 'Sesi perangkat telah berakhir. Silakan masuk kembali.';
    await _clearSession(notify: true);
  }

  Future<bool> _perform(Future<void> Function() action) async {
    if (_busy) return false;
    _busy = true;
    _errorMessage = null;
    _notify();
    try {
      await action();
      return true;
    } on CloudApiException catch (error) {
      _errorMessage = error.message;
      return false;
    } catch (_) {
      _errorMessage = 'Terjadi kesalahan tak terduga. Coba lagi.';
      return false;
    } finally {
      _busy = false;
      _notify();
    }
  }

  String _requireToken() {
    final token = _session?.token;
    if (token == null || token.isEmpty) {
      throw const CloudApiException(
        'Sesi berakhir. Silakan masuk kembali.',
        code: 'UNAUTHORIZED',
        status: 401,
      );
    }
    return token;
  }

  Future<void> _setSession(CloudSession session) async {
    _session = session;
    _devices = const [];
    _pairingCode = null;
    _errorMessage = null;
    await _persistSession();
  }

  Future<void> _persistSession() async {
    final session = _session;
    if (session == null) return;
    await _sessionStore.write(jsonEncode(session.toJson()));
  }

  Future<void> _loadDevices() async {
    final token = _requireToken();
    final devices = await _api.listDevices(token);
    _devices = devices;
    final currentId = _session?.device.id;
    if (currentId != null) {
      final current = devices.where((d) => d.id == currentId).firstOrNull;
      if (current != null) {
        _session = _session?.copyWith(device: current);
        await _persistSession();
      }
    }
  }

  Future<void> _clearSession({required bool notify}) async {
    _session = null;
    _devices = const [];
    _pairingCode = null;
    try {
      await _sessionStore.delete();
    } catch (_) {
      // Ignore storage errors while clearing.
    }
    if (notify) _notify();
  }

  @override
  void dispose() {
    _disposed = true;
    _api.close();
    super.dispose();
  }
}
