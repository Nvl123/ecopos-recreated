import 'dart:convert';

import 'package:eco_pos/data/cloud/cloud_auth_api.dart';
import 'package:eco_pos/data/cloud/cloud_models.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

CloudSession sampleCloudSession({
  String token = 'token-1',
  String storeName = 'Toko Uji',
  String email = 'toko@example.com',
  String deviceId = 'device-1',
  String deviceName = 'Perangkat Kasir',
}) {
  final store = CloudStore(
    id: 'store-1',
    name: storeName,
    email: email,
    createdAt: 1000,
  );
  final device = CloudDevice(
    id: deviceId,
    storeId: store.id,
    name: deviceName,
    platform: 'android',
    createdAt: 2000,
    isCurrent: true,
  );
  return CloudSession(token: token, store: store, device: device);
}

/// In-memory fake of [CloudAuthApi] used by controller/widget tests.
class FakeCloudAuthApi extends CloudAuthApi {
  FakeCloudAuthApi()
    : super(
        client: MockClient((_) async => http.Response('{}', 500)),
        baseUrl: 'https://cloud.test',
      );

  final List<String> calls = [];
  final Map<String, CloudApiException> errors = {};

  CloudSession session = sampleCloudSession();
  List<CloudDevice> devices = [sampleCloudSession().device];
  PairingCodeInfo pairingCode = PairingCodeInfo(
    code: 'ABC234',
    expiresAt: DateTime.now()
        .add(const Duration(minutes: 10))
        .millisecondsSinceEpoch,
    expiresInMinutes: 10,
  );

  String? lastRegisterEmail;
  String? lastRegisterStoreName;
  String? lastLoginEmail;
  String? lastPairCode;
  String? lastPairDeviceName;
  String? lastRevokeId;
  String? lastLogoutToken;
  int pairingCodeMinutes = 10;
  int listDevicesCalls = 0;

  void _maybeThrow(String call) {
    final error = errors[call];
    if (error != null) throw error;
  }

  @override
  Future<CloudSession> register({
    required String storeName,
    required String email,
    required String password,
    required String deviceName,
    required String platform,
  }) async {
    calls.add('register');
    lastRegisterStoreName = storeName;
    lastRegisterEmail = email;
    _maybeThrow('register');
    final store = CloudStore(
      id: 'store-1',
      name: storeName,
      email: email,
      createdAt: 1000,
    );
    final device = CloudDevice(
      id: 'device-1',
      storeId: store.id,
      name: deviceName,
      platform: platform,
      createdAt: 2000,
      isCurrent: true,
    );
    session = CloudSession(token: 'token-register', store: store, device: device);
    devices = [device];
    return session;
  }

  @override
  Future<CloudSession> login({
    required String email,
    required String password,
    required String deviceName,
    required String platform,
  }) async {
    calls.add('login');
    lastLoginEmail = email;
    _maybeThrow('login');
    final old = session;
    final device = CloudDevice(
      id: 'device-login',
      storeId: old.store.id,
      name: deviceName,
      platform: platform,
      createdAt: 3000,
      isCurrent: true,
    );
    session = CloudSession(
      token: 'token-login',
      store: old.store,
      device: device,
    );
    devices = [...devices, device];
    return session;
  }

  @override
  Future<CloudProfile> me(String token) async {
    calls.add('me');
    _maybeThrow('me');
    return CloudProfile(store: session.store, device: session.device);
  }

  @override
  Future<void> logout(String token) async {
    calls.add('logout');
    lastLogoutToken = token;
    _maybeThrow('logout');
  }

  @override
  Future<PairingCodeInfo> createPairingCode(
    String token, {
    int expiresInMinutes = 10,
  }) async {
    calls.add('createPairingCode');
    pairingCodeMinutes = expiresInMinutes;
    _maybeThrow('createPairingCode');
    return pairingCode;
  }

  @override
  Future<CloudSession> pairDevice({
    required String code,
    required String deviceName,
    required String platform,
  }) async {
    calls.add('pairDevice');
    lastPairCode = code;
    lastPairDeviceName = deviceName;
    _maybeThrow('pairDevice');
    final old = session;
    final device = CloudDevice(
      id: 'device-paired',
      storeId: old.store.id,
      name: deviceName,
      platform: platform,
      createdAt: 4000,
      isCurrent: true,
    );
    session = CloudSession(
      token: 'token-paired',
      store: old.store,
      device: device,
    );
    devices = [...devices, device];
    return session;
  }

  @override
  Future<List<CloudDevice>> listDevices(String token) async {
    calls.add('listDevices');
    listDevicesCalls += 1;
    _maybeThrow('listDevices');
    return [
      for (final device in devices)
        device.copyWith(isCurrent: device.id == session.device.id),
    ];
  }

  @override
  Future<CloudDevice> revokeDevice(String token, String deviceId) async {
    calls.add('revokeDevice');
    lastRevokeId = deviceId;
    _maybeThrow('revokeDevice');
    final index = devices.indexWhere((d) => d.id == deviceId);
    final existing = index == -1
        ? CloudDevice(
            id: deviceId,
            storeId: session.store.id,
            name: 'Perangkat',
            platform: 'android',
            createdAt: 1,
          )
        : devices[index];
    final revoked = existing.copyWith(
      revokedAt: DateTime.now().millisecondsSinceEpoch,
      isCurrent: existing.id == session.device.id,
    );
    if (index != -1) {
      devices[index] = revoked;
    }
    return revoked;
  }
}

http.Response jsonResponse(Map<String, dynamic> body, {int status = 200}) {
  return http.Response(
    jsonEncode(body),
    status,
    headers: {'content-type': 'application/json; charset=utf-8'},
  );
}

/// Minimal request body helper for api tests.
Map<String, dynamic> decodeRequestBody(http.Request request) {
  return Map<String, dynamic>.from(jsonDecode(request.body) as Map);
}
