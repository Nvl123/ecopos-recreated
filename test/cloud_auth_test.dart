import 'dart:convert';

import 'package:eco_pos/data/cloud/cloud_auth_api.dart';
import 'package:eco_pos/data/cloud/cloud_auth_controller.dart';
import 'package:eco_pos/data/cloud/cloud_models.dart';
import 'package:eco_pos/data/cloud/session_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'support/fake_cloud_auth_api.dart';

Map<String, dynamic> sessionJson() => {
  'token': 'jwt-token',
  'store': {
    'id': 'store-1',
    'name': 'Toko Contoh',
    'email': 'toko@example.com',
    'createdAt': 1000,
  },
  'device': {
    'id': 'device-1',
    'storeId': 'store-1',
    'name': 'HP Kasir',
    'platform': 'android',
    'lastSyncAt': null,
    'createdAt': 2000,
    'revokedAt': null,
  },
};

void main() {
  group('CloudAuthApi', () {
    test('register posts JSON to /auth/register and parses session', () async {
      late http.Request captured;
      final client = MockClient((request) async {
        captured = request;
        return jsonResponse(sessionJson(), status: 201);
      });
      final api = CloudAuthApi(
        client: client,
        baseUrl: 'https://api.example.com/',
      );

      final session = await api.register(
        storeName: 'Toko Contoh',
        email: 'toko@example.com',
        password: 'rahasia123',
        deviceName: 'HP Kasir',
        platform: 'android',
      );

      expect(session.token, 'jwt-token');
      expect(session.store.name, 'Toko Contoh');
      expect(session.device.id, 'device-1');
      expect(captured.method, 'POST');
      expect(
        captured.url.toString(),
        'https://api.example.com/auth/register',
      );
      expect(captured.headers['Authorization'], isNull);
      expect(decodeRequestBody(captured), {
        'storeName': 'Toko Contoh',
        'email': 'toko@example.com',
        'password': 'rahasia123',
        'deviceName': 'HP Kasir',
        'platform': 'android',
      });
    });

    test('maps API error body to CloudApiException', () async {
      final api = CloudAuthApi(
        client: MockClient(
          (_) async => jsonResponse({
            'error': 'INVALID_CREDENTIALS',
            'message': 'Email atau kata sandi salah.',
          }, status: 401),
        ),
        baseUrl: 'https://api.example.com',
      );

      await expectLater(
        api.login(
          email: 'toko@example.com',
          password: 'salah',
          deviceName: 'HP Kasir',
          platform: 'android',
        ),
        throwsA(
          isA<CloudApiException>()
              .having((e) => e.code, 'code', 'INVALID_CREDENTIALS')
              .having(
                (e) => e.message,
                'message',
                'Email atau kata sandi salah.',
              )
              .having((e) => e.status, 'status', 401)
              .having((e) => e.isUnauthorized, 'isUnauthorized', isTrue),
        ),
      );
    });

    test('maps network failure to NETWORK_ERROR exception', () async {
      final api = CloudAuthApi(
        client: MockClient((_) async {
          throw http.ClientException('connection refused');
        }),
        baseUrl: 'https://api.example.com',
      );

      await expectLater(
        api.me('token'),
        throwsA(
          isA<CloudApiException>()
              .having((e) => e.code, 'code', 'NETWORK_ERROR')
              .having((e) => e.status, 'status', 0)
              .having((e) => e.isNetworkError, 'isNetworkError', isTrue),
        ),
      );
    });

    test('pairing, device list, and revoke send bearer token', () async {
      final requests = <String>[];
      final client = MockClient((request) async {
        requests.add('${request.method} ${request.url.path}');
        if (request.url.path == '/devices/pair') {
          expect(request.headers['Authorization'], isNull);
        } else {
          expect(request.headers['Authorization'], 'Bearer jwt-token');
        }
        if (request.method == 'POST' &&
            request.url.path == '/devices/pairing-codes') {
          expect(decodeRequestBody(request), {'expiresInMinutes': 15});
          return jsonResponse({
            'code': 'ABC234',
            'expiresAt': 5000,
            'expiresInMinutes': 15,
          }, status: 201);
        }
        if (request.method == 'POST' && request.url.path == '/devices/pair') {
          expect(decodeRequestBody(request), {
            'code': 'ABC234',
            'name': 'HP Baru',
            'platform': 'android',
          });
          return jsonResponse(sessionJson(), status: 201);
        }
        if (request.method == 'GET' && request.url.path == '/devices') {
          return jsonResponse({
            'devices': [
              {
                ...sessionJson()['device'] as Map<String, dynamic>,
                'isCurrent': true,
              },
            ],
          });
        }
        if (request.method == 'DELETE' &&
            request.url.path == '/devices/device-1') {
          return jsonResponse({
            'device': {
              ...sessionJson()['device'] as Map<String, dynamic>,
              'revokedAt': 9999,
              'isCurrent': true,
            },
          });
        }
        return jsonResponse({'error': 'NOT_FOUND'}, status: 404);
      });
      final api = CloudAuthApi(
        client: client,
        baseUrl: 'https://api.example.com',
      );

      final code = await api.createPairingCode(
        'jwt-token',
        expiresInMinutes: 15,
      );
      expect(code.code, 'ABC234');
      expect(code.expiresInMinutes, 15);

      final paired = await api.pairDevice(
        code: 'ABC234',
        deviceName: 'HP Baru',
        platform: 'android',
      );
      expect(paired.token, 'jwt-token');

      final devices = await api.listDevices('jwt-token');
      expect(devices, hasLength(1));
      expect(devices.single.isCurrent, isTrue);

      final revoked = await api.revokeDevice('jwt-token', 'device-1');
      expect(revoked.revokedAt, 9999);

      expect(requests, [
        'POST /devices/pairing-codes',
        'POST /devices/pair',
        'GET /devices',
        'DELETE /devices/device-1',
      ]);
    });
  });

  group('CloudAuthController', () {
    test('register stores session and loads devices', () async {
      final api = FakeCloudAuthApi();
      final store = InMemorySessionStore();
      final controller = CloudAuthController(api: api, sessionStore: store);
      addTearDown(controller.dispose);

      final ok = await controller.register(
        storeName: 'Toko Uji',
        email: 'toko@example.com',
        password: 'rahasia123',
        deviceName: 'Kasir 1',
      );

      expect(ok, isTrue);
      expect(controller.isSignedIn, isTrue);
      expect(controller.store?.name, 'Toko Uji');
      expect(controller.currentDevice?.name, 'Kasir 1');
      expect(controller.devices, hasLength(1));
      expect(controller.devices.single.isCurrent, isTrue);
      expect(api.calls, ['register', 'listDevices']);

      final persisted = await store.read();
      expect(persisted, isNotNull);
      final json = jsonDecode(persisted!) as Map<String, dynamic>;
      expect(json['token'], 'token-register');
      expect((json['store'] as Map)['name'], 'Toko Uji');
    });

    test('login failure exposes error message and clears busy state', () async {
      final api = FakeCloudAuthApi()
        ..errors['login'] = const CloudApiException(
          'Email atau kata sandi salah.',
          code: 'INVALID_CREDENTIALS',
          status: 401,
        );
      final controller = CloudAuthController(
        api: api,
        sessionStore: InMemorySessionStore(),
      );
      addTearDown(controller.dispose);

      final ok = await controller.login(
        email: 'toko@example.com',
        password: 'salah',
        deviceName: 'Kasir 1',
      );

      expect(ok, isFalse);
      expect(controller.isSignedIn, isFalse);
      expect(controller.isBusy, isFalse);
      expect(controller.errorMessage, 'Email atau kata sandi salah.');

      controller.clearError();
      expect(controller.errorMessage, isNull);
    });

    test('restoreSession refreshes cached session and devices', () async {
      final sessionStore = InMemorySessionStore(
        jsonEncode(sampleCloudSession(token: 'cached-token').toJson()),
      );
      final api = FakeCloudAuthApi();
      final controller = CloudAuthController(
        api: api,
        sessionStore: sessionStore,
      );
      addTearDown(controller.dispose);

      await controller.restoreSession();

      expect(controller.isInitialized, isTrue);
      expect(controller.isSignedIn, isTrue);
      expect(controller.session?.token, 'cached-token');
      expect(api.calls, ['me', 'listDevices']);
      expect(controller.devices, hasLength(1));
    });

    test('restoreSession keeps cached session when offline', () async {
      final sessionStore = InMemorySessionStore(
        jsonEncode(sampleCloudSession(token: 'cached-token').toJson()),
      );
      final api = FakeCloudAuthApi()
        ..errors['me'] = const CloudApiException(
          'Offline',
          code: 'NETWORK_ERROR',
        );
      final controller = CloudAuthController(
        api: api,
        sessionStore: sessionStore,
      );
      addTearDown(controller.dispose);

      await controller.restoreSession();

      expect(controller.isSignedIn, isTrue);
      expect(controller.session?.token, 'cached-token');
      expect(await sessionStore.read(), isNotNull);
    });

    test('restoreSession clears cached session when unauthorized', () async {
      final sessionStore = InMemorySessionStore(
        jsonEncode(sampleCloudSession(token: 'revoked-token').toJson()),
      );
      final api = FakeCloudAuthApi()
        ..errors['me'] = const CloudApiException(
          'Token tidak valid',
          code: 'UNAUTHORIZED',
          status: 401,
        );
      final controller = CloudAuthController(
        api: api,
        sessionStore: sessionStore,
      );
      addTearDown(controller.dispose);

      await controller.restoreSession();

      expect(controller.isSignedIn, isFalse);
      expect(await sessionStore.read(), isNull);
    });

    test('pairing code, pairing device, revoke, and logout flows', () async {
      final api = FakeCloudAuthApi();
      final sessionStore = InMemorySessionStore();
      final controller = CloudAuthController(
        api: api,
        sessionStore: sessionStore,
      );
      addTearDown(controller.dispose);

      await controller.register(
        storeName: 'Toko Uji',
        email: 'toko@example.com',
        password: 'rahasia123',
        deviceName: 'Kasir 1',
      );

      final codeOk = await controller.createPairingCode(expiresInMinutes: 7);
      expect(codeOk, isTrue);
      expect(controller.pairingCode?.code, 'ABC234');
      expect(api.pairingCodeMinutes, 7);

      final pairOk = await controller.pairDevice(
        code: 'ABC234',
        deviceName: 'Kasir 2',
      );
      expect(pairOk, isTrue);
      expect(controller.currentDevice?.id, 'device-paired');
      expect(controller.currentDevice?.name, 'Kasir 2');
      expect(controller.pairingCode, isNull);
      expect(api.lastPairCode, 'ABC234');
      expect(api.lastPairDeviceName, 'Kasir 2');

      // Other device revocation updates the list without signing out.
      final otherOk = await controller.revokeDevice('device-1');
      expect(otherOk, isTrue);
      expect(controller.isSignedIn, isTrue);
      expect(
        controller.devices.firstWhere((d) => d.id == 'device-1').isActive,
        isFalse,
      );

      // Revoking current device clears the local session.
      final currentOk = await controller.revokeDevice('device-paired');
      expect(currentOk, isTrue);
      expect(controller.isSignedIn, isFalse);
      expect(await sessionStore.read(), isNull);

      // Login again then logout clears storage and calls API.
      await controller.login(
        email: 'toko@example.com',
        password: 'rahasia123',
        deviceName: 'Kasir 3',
      );
      expect(controller.isSignedIn, isTrue);
      await controller.logout();
      expect(controller.isSignedIn, isFalse);
      expect(controller.devices, isEmpty);
      expect(api.lastLogoutToken, 'token-login');
      expect(await sessionStore.read(), isNull);
    });

    test('refreshDevices accepts updated device list', () async {
      final api = FakeCloudAuthApi();
      final controller = CloudAuthController(
        api: api,
        sessionStore: InMemorySessionStore(),
      );
      addTearDown(controller.dispose);
      await controller.register(
        storeName: 'Toko Uji',
        email: 'toko@example.com',
        password: 'rahasia123',
        deviceName: 'Kasir 1',
      );

      api.devices = [
        ...api.devices,
        const CloudDevice(
          id: 'device-2',
          storeId: 'store-1',
          name: 'Kasir 2',
          platform: 'android',
          createdAt: 5000,
        ),
      ];
      final ok = await controller.refreshDevices();
      expect(ok, isTrue);
      expect(controller.devices, hasLength(2));
      expect(controller.currentDevice?.isCurrent, isTrue);
    });
  });
}
