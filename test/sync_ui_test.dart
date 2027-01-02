import 'dart:convert';

import 'package:drift/native.dart';
import 'package:eco_pos/data/cloud/cloud_auth_controller.dart';
import 'package:eco_pos/data/cloud/session_store.dart';
import 'package:eco_pos/data/local/app_database.dart';
import 'package:eco_pos/data/repositories/repositories.dart';
import 'package:eco_pos/data/sync/cloud_sync_api.dart';
import 'package:eco_pos/data/sync/connectivity_monitor.dart';
import 'package:eco_pos/data/sync/sync_controller.dart';
import 'package:eco_pos/data/sync/sync_models.dart';
import 'package:eco_pos/main.dart';
import 'package:eco_pos/state.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'support/fake_cloud_auth_api.dart';

class _NoopSyncApi extends CloudSyncApi {
  _NoopSyncApi()
    : super(
        client: MockClient((_) async => http.Response('{}', 500)),
        baseUrl: 'https://cloud.test',
      );

  int syncCalls = 0;

  @override
  Future<SyncPushResponse> push({
    required String token,
    required List<SyncPushOp> ops,
  }) async {
    syncCalls += 1;
    return SyncPushResponse(
      serverTime: 5000,
      applied: ops.length,
      skipped: 0,
      duplicates: 0,
      rejected: 0,
      results: [
        for (final op in ops)
          SyncPushOpResult(opId: op.opId, status: 'applied'),
      ],
    );
  }

  @override
  Future<SyncPullResponse> pull({
    required String token,
    required int since,
    String? cursor,
    int limit = 500,
  }) async {
    syncCalls += 1;
    return SyncPullResponse(
      changes: const [],
      hasMore: false,
      nextCursor: null,
      nextSince: since,
      serverTime: 5000,
    );
  }
}

Future<void> _loadFonts() async {
  final loader = FontLoader('Roboto')
    ..addFont(rootBundle.load('assets/fonts/Roboto-Light.ttf'))
    ..addFont(rootBundle.load('assets/fonts/Roboto-Regular.ttf'))
    ..addFont(rootBundle.load('assets/fonts/Roboto-Medium.ttf'))
    ..addFont(rootBundle.load('assets/fonts/Roboto-Bold.ttf'))
    ..addFont(rootBundle.load('assets/fonts/Roboto-Black.ttf'));
  await loader.load();
}

void main() {
  setUpAll(_loadFonts);

  testWidgets('badge sync di Beranda membuka Akun saat belum login', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 704);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final state = EcoState(
      auth: CloudAuthController(
        api: FakeCloudAuthApi(),
        sessionStore: InMemorySessionStore(),
      ),
    );
    await tester.pumpWidget(
      EcoApp(state: state, ownsState: true, showSplash: false),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('home-sync-badge')), findsOneWidget);
    expect(find.text('Lokal'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('home-sync-badge')));
    await tester.pumpAndSettle();
    expect(find.text('Akun & Perangkat'), findsOneWidget);
  });

  testWidgets('badge sync dan kartu SINKRONISASI memicu sync manual', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 704);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final db = AppDatabase.forTesting(NativeDatabase.memory());
    final repos = EcoRepositories(db);
    final auth = CloudAuthController(
      api: FakeCloudAuthApi(),
      sessionStore: InMemorySessionStore(
        jsonEncode(sampleCloudSession(token: 'tok-ui').toJson()),
      ),
    );
    await auth.restoreSession();
    final syncApi = _NoopSyncApi();
    final connectivity = StaticConnectivityMonitor(initialOnline: true);
    final sync = SyncController(
      auth: auth,
      repositories: repos,
      api: syncApi,
      connectivity: connectivity,
      pollInterval: Duration.zero,
    );
    final state = EcoState(
      repositories: repos,
      closeDatabaseOnDispose: true,
      auth: auth,
      sync: sync,
    );
    await state.initialize();

    await tester.pumpWidget(
      EcoApp(state: state, ownsState: true, showSplash: false),
    );
    await tester.pumpAndSettle();

    expect(find.text('Tersinkron'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('home-sync-badge')));
    await tester.pumpAndSettle();
    expect(syncApi.syncCalls, greaterThanOrEqualTo(1));

    await tester.tap(find.byKey(const ValueKey('nav-more')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Akun & Perangkat'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Akun & Perangkat'));
    await tester.pumpAndSettle();

    expect(find.text('SINKRONISASI'), findsOneWidget);
    expect(find.byKey(const ValueKey('sync-now-button')), findsOneWidget);
    await tester.ensureVisible(find.byKey(const ValueKey('sync-now-button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('sync-now-button')));
    await tester.pumpAndSettle();

    expect(find.text('0 tertunda'), findsOneWidget);
    expect(find.textContaining('Sinkronisasi selesai'), findsOneWidget);

    connectivity.dispose();
  });
}
