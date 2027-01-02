import 'package:eco_pos/data/cloud/cloud_auth_api.dart';
import 'package:eco_pos/data/cloud/cloud_auth_controller.dart';
import 'package:eco_pos/data/cloud/session_store.dart';
import 'package:eco_pos/main.dart';
import 'package:eco_pos/state.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fake_cloud_auth_api.dart';

Future<void> _loadFonts() async {
  final loader = FontLoader('Roboto')
    ..addFont(rootBundle.load('assets/fonts/Roboto-Light.ttf'))
    ..addFont(rootBundle.load('assets/fonts/Roboto-Regular.ttf'))
    ..addFont(rootBundle.load('assets/fonts/Roboto-Medium.ttf'))
    ..addFont(rootBundle.load('assets/fonts/Roboto-Bold.ttf'))
    ..addFont(rootBundle.load('assets/fonts/Roboto-Black.ttf'));
  await loader.load();
}

Future<void> _pumpApp(
  WidgetTester tester, {
  required FakeCloudAuthApi api,
  InMemorySessionStore? sessionStore,
}) async {
  tester.view.physicalSize = const Size(360, 704);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  final state = EcoState(
    auth: CloudAuthController(
      api: api,
      sessionStore: sessionStore ?? InMemorySessionStore(),
    ),
  );
  await tester.pumpWidget(
    EcoApp(state: state, ownsState: true, showSplash: false),
  );
  await tester.pumpAndSettle();
}

Future<void> _openAccountScreen(WidgetTester tester) async {
  await tester.tap(find.byKey(const ValueKey('nav-more')));
  await tester.pumpAndSettle();
  await tester.ensureVisible(find.text('Akun & Perangkat'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Akun & Perangkat'));
  await tester.pumpAndSettle();
}

Future<void> _dismissSnack(WidgetTester tester) async {
  await tester.pump(const Duration(seconds: 3));
  await tester.pumpAndSettle();
}

Future<void> _tapVisible(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(_loadFonts);

  testWidgets('daftar akun toko menampilkan akun, perangkat, dan kode pairing', (
    tester,
  ) async {
    final api = FakeCloudAuthApi();
    final sessionStore = InMemorySessionStore();
    await _pumpApp(tester, api: api, sessionStore: sessionStore);

    await _openAccountScreen(tester);
    expect(find.text('MASUK KE AKUN'), findsOneWidget);
    expect(find.text('Kode Pairing'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('auth-mode-register')));
    await tester.pumpAndSettle();
    expect(find.text('BUAT AKUN'), findsOneWidget);

    await tester.enterText(
      find.byKey(const ValueKey('auth-store-name')),
      'Toko Uji',
    );
    await tester.enterText(
      find.byKey(const ValueKey('auth-email')),
      'toko@example.com',
    );
    await tester.enterText(
      find.byKey(const ValueKey('auth-password')),
      'rahasia123',
    );
    await tester.enterText(
      find.byKey(const ValueKey('auth-device-name')),
      'HP Kasir 1',
    );

    await _tapVisible(tester, find.byKey(const ValueKey('auth-submit')));
    await tester.pumpAndSettle();

    expect(api.calls, containsAll(['register', 'listDevices']));
    expect(api.lastRegisterStoreName, 'Toko Uji');
    expect(find.text('Toko Uji'), findsOneWidget);
    expect(find.text('toko@example.com'), findsOneWidget);
    expect(find.text('BUAT KODE PAIRING'), findsOneWidget);
    expect(find.text('HP Kasir 1'), findsNWidgets(2));
    expect(find.text('PERANGKAT TERDAFTAR (1)'), findsOneWidget);
    expect(await sessionStore.read(), contains('token-register'));

    await _tapVisible(
      tester,
      find.byKey(const ValueKey('pairing-create-button')),
    );
    await tester.pumpAndSettle();
    expect(api.calls, contains('createPairingCode'));
    expect(find.text('ABC234'), findsOneWidget);
    expect(find.textContaining('Berlaku sampai'), findsOneWidget);
  });

  testWidgets('login, cabut perangkat lain, lalu keluar akun', (tester) async {
    final api = FakeCloudAuthApi();
    api.session = sampleCloudSession(
      token: 'token-awal',
      deviceId: 'device-1',
      deviceName: 'Kasir Lama',
    );
    api.devices = [
      sampleCloudSession(
        deviceId: 'device-1',
        deviceName: 'Kasir Lama',
      ).device,
    ];
    final sessionStore = InMemorySessionStore();
    await _pumpApp(tester, api: api, sessionStore: sessionStore);

    await _openAccountScreen(tester);
    expect(find.text('Masuk').evaluate().isNotEmpty, isTrue);

    await tester.enterText(
      find.byKey(const ValueKey('auth-email')),
      'toko@example.com',
    );
    await tester.enterText(
      find.byKey(const ValueKey('auth-password')),
      'rahasia123',
    );
    await tester.enterText(
      find.byKey(const ValueKey('auth-device-name')),
      'Kasir Baru',
    );
    await _tapVisible(tester, find.byKey(const ValueKey('auth-submit')));
    await tester.pumpAndSettle();

    expect(api.calls, contains('login'));
    expect(api.lastLoginEmail, 'toko@example.com');
    expect(find.text('Kasir Lama'), findsOneWidget);
    expect(find.text('Kasir Baru'), findsNWidgets(2));
    await _dismissSnack(tester);

    await _tapVisible(tester, find.byKey(const ValueKey('revoke-device-1')));
    expect(find.text('Cabut Perangkat'), findsOneWidget);
    await tester.tap(find.text('Cabut'));
    await tester.pumpAndSettle();

    expect(api.lastRevokeId, 'device-1');
    expect(find.text('DICABUT'), findsOneWidget);
    expect(find.byKey(const ValueKey('revoke-device-1')), findsNothing);
    await _dismissSnack(tester);

    await _tapVisible(tester, find.byKey(const ValueKey('auth-logout')));
    expect(find.text('Keluar Akun'), findsOneWidget);
    await tester.tap(find.text('Keluar'));
    await tester.pumpAndSettle();

    expect(api.calls, contains('logout'));
    expect(api.lastLogoutToken, 'token-login');
    expect(await sessionStore.read(), isNull);
    expect(find.text('MASUK KE AKUN'), findsOneWidget);
  });

  testWidgets('hubungkan perangkat baru dengan kode pairing', (tester) async {
    final api = FakeCloudAuthApi();
    final sessionStore = InMemorySessionStore();
    await _pumpApp(tester, api: api, sessionStore: sessionStore);

    await _openAccountScreen(tester);
    await tester.tap(find.byKey(const ValueKey('auth-mode-pair')));
    await tester.pumpAndSettle();
    expect(find.text('HUBUNGKAN PERANGKAT'), findsOneWidget);

    await tester.enterText(
      find.byKey(const ValueKey('auth-pairing-code')),
      'abc234',
    );
    await tester.enterText(
      find.byKey(const ValueKey('auth-device-name')),
      'Kasir Cabang',
    );
    await _tapVisible(tester, find.byKey(const ValueKey('auth-submit')));
    await tester.pumpAndSettle();

    expect(api.calls, containsAll(['pairDevice', 'listDevices']));
    expect(api.lastPairCode, 'ABC234');
    expect(api.lastPairDeviceName, 'Kasir Cabang');
    expect(await sessionStore.read(), contains('token-paired'));
    expect(find.text('Toko Uji'), findsOneWidget);
    expect(find.text('Kasir Cabang'), findsNWidgets(2));
  });

  testWidgets('menampilkan validasi dan error login dari server', (
    tester,
  ) async {
    final api = FakeCloudAuthApi();
    await _pumpApp(tester, api: api);

    await _openAccountScreen(tester);
    await _tapVisible(tester, find.byKey(const ValueKey('auth-submit')));
    expect(find.text('Email dan kata sandi wajib diisi.'), findsOneWidget);
    expect(api.calls.where((call) => call == 'login'), isEmpty);

    api.errors['login'] = const CloudApiException(
      'Email atau kata sandi salah.',
      code: 'INVALID_CREDENTIALS',
      status: 401,
    );
    await tester.enterText(
      find.byKey(const ValueKey('auth-email')),
      'toko@example.com',
    );
    await tester.enterText(
      find.byKey(const ValueKey('auth-password')),
      'salah-sekali',
    );
    await _tapVisible(tester, find.byKey(const ValueKey('auth-submit')));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('auth-error')), findsOneWidget);
    expect(find.text('Email atau kata sandi salah.'), findsOneWidget);
    expect(find.text('MASUK KE AKUN'), findsOneWidget);
  });
}
