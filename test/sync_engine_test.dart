import 'dart:convert';

import 'package:drift/native.dart';
import 'package:eco_pos/data/cloud/cloud_auth_api.dart';
import 'package:eco_pos/data/cloud/cloud_auth_controller.dart';
import 'package:eco_pos/data/cloud/session_store.dart';
import 'package:eco_pos/data/local/app_database.dart';
import 'package:eco_pos/data/repositories/repositories.dart';
import 'package:eco_pos/data/sync/cloud_sync_api.dart';
import 'package:eco_pos/data/sync/connectivity_monitor.dart';
import 'package:eco_pos/data/sync/sync_controller.dart';
import 'package:eco_pos/data/sync/sync_models.dart';
import 'package:eco_pos/data/sync/sync_outbox_mapper.dart';
import 'package:eco_pos/data/sync/sync_pull_applier.dart';
import 'package:eco_pos/models.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'support/fake_cloud_auth_api.dart';

class _FakeSyncApi extends CloudSyncApi {
  _FakeSyncApi()
    : super(
        client: MockClient((_) async => http.Response('{}', 500)),
        baseUrl: 'https://cloud.test',
      );

  final List<List<SyncPushOp>> pushBatches = [];
  final List<({int since, String? cursor, int limit})> pullCalls = [];

  Future<SyncPushResponse> Function(List<SyncPushOp> ops)? onPush;
  Future<SyncPullResponse> Function(int since, String? cursor, int limit)?
  onPull;

  @override
  Future<SyncPushResponse> push({
    required String token,
    required List<SyncPushOp> ops,
  }) async {
    pushBatches.add(ops);
    if (onPush != null) return onPush!(ops);
    return SyncPushResponse(
      serverTime: 10000,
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
    pullCalls.add((since: since, cursor: cursor, limit: limit));
    if (onPull != null) return onPull!(since, cursor, limit);
    return SyncPullResponse(
      changes: const [],
      hasMore: false,
      nextCursor: null,
      nextSince: since,
      serverTime: 10000,
    );
  }
}

void main() {
  group('CloudSyncApi', () {
    test('push and pull send bearer token, body, and query params', () async {
      final seen = <String>[];
      final api = CloudSyncApi(
        baseUrl: 'https://api.example.com/',
        client: MockClient((request) async {
          seen.add('${request.method} ${request.url}');
          expect(request.headers['Authorization'], 'Bearer tok-1');
          if (request.url.path == '/sync/push') {
            final body = decodeRequestBody(request);
            expect((body['ops'] as List), hasLength(1));
            return jsonResponse({
              'serverTime': 5000,
              'applied': 1,
              'skipped': 0,
              'duplicates': 0,
              'rejected': 0,
              'results': [
                {'opId': 'op-1', 'status': 'applied'},
              ],
            });
          }
          return jsonResponse({
            'changes': [
              {
                'entityType': 'categories',
                'entityId': 'cat-1',
                'serverUpdatedAt': 5001,
                'deleted': false,
                'data': {'id': 'cat-1', 'name': 'Kopi', 'color_value': 1},
              },
            ],
            'hasMore': false,
            'nextCursor': null,
            'nextSince': 5001,
            'serverTime': 5002,
          });
        }),
      );

      final pushRes = await api.push(
        token: 'tok-1',
        ops: const [
          SyncPushOp(
            opId: 'op-1',
            entityType: 'categories',
            entityId: 'cat-1',
            operation: 'UPSERT',
            payload: {'id': 'cat-1', 'name': 'Kopi'},
          ),
        ],
      );
      expect(pushRes.applied, 1);
      expect(pushRes.results.single.isComplete, isTrue);

      final pullRes = await api.pull(
        token: 'tok-1',
        since: 100,
        cursor: 'cur-1',
        limit: 50,
      );
      expect(pullRes.changes, hasLength(1));
      expect(pullRes.nextSince, 5001);
      expect(seen, [
        'POST https://api.example.com/sync/push',
        'GET https://api.example.com/sync/pull?since=100&limit=50&cursor=cur-1',
      ]);
    });

    test('maps network and HTTP errors to CloudApiException', () async {
      final offlineApi = CloudSyncApi(
        baseUrl: 'https://api.example.com',
        client: MockClient((_) async => throw http.ClientException('offline')),
      );
      await expectLater(
        offlineApi.pull(token: 't', since: 0),
        throwsA(
          isA<CloudApiException>().having(
            (e) => e.isNetworkError,
            'isNetworkError',
            isTrue,
          ),
        ),
      );

      final authApi = CloudSyncApi(
        baseUrl: 'https://api.example.com',
        client: MockClient(
          (_) async => jsonResponse({
            'error': 'UNAUTHORIZED',
            'message': 'Token dicabut',
          }, status: 401),
        ),
      );
      await expectLater(
        authApi.pull(token: 't', since: 0),
        throwsA(
          isA<CloudApiException>()
              .having((e) => e.isUnauthorized, 'isUnauthorized', isTrue)
              .having((e) => e.message, 'message', 'Token dicabut'),
        ),
      );
    });
  });

  group('SyncController', () {
    late AppDatabase db;
    late EcoRepositories repos;
    late FakeCloudAuthApi authApi;
    late CloudAuthController auth;
    late _FakeSyncApi syncApi;
    late StaticConnectivityMonitor connectivity;

    setUp(() async {
      db = AppDatabase.forTesting(NativeDatabase.memory());
      repos = EcoRepositories(db);
      authApi = FakeCloudAuthApi();
      auth = CloudAuthController(
        api: authApi,
        sessionStore: InMemorySessionStore(
          jsonEncode(sampleCloudSession(token: 'tok-sync').toJson()),
        ),
      );
      await auth.restoreSession();
      syncApi = _FakeSyncApi();
      connectivity = StaticConnectivityMonitor(initialOnline: true);
    });

    tearDown(() async {
      connectivity.dispose();
      auth.dispose();
      await db.close();
    });

    test('hydrates product/transaction/discount outbox, skips local keys, chunks pushes, and drains outbox', () async {
      await repos.settings.setValue('db_initialized_v1', 'true');
      await repos.settings.setValue('currency', 'IDR');
      await repos.categories.upsert(
        const CategoryItem(id: 'cat-1', name: 'Minuman', color: Color(0xFF00AA00)),
      );
      final product = Product(
        id: 'prod-1',
        name: 'Kopi Susu',
        sku: 'KP-1',
        category: 'Minuman',
        price: 15000,
        costPrice: 8000,
        stock: 10,
        trackStock: true,
        hasVariants: true,
        wholesaleEnabled: true,
        options: const [
          ProductOption(id: 'opt-1', name: 'Boba', extraPrice: 3000),
        ],
        variants: const [
          ProductVariant(
            id: 'var-1',
            name: 'Besar',
            price: 20000,
            costPrice: 10000,
            stock: 5,
            trackStock: true,
          ),
        ],
        wholesales: const [
          ProductWholesale(id: 'ws-1', minimumQty: 10, price: 13000),
        ],
      );
      await repos.products.upsert(product);
      await repos.discounts.upsert(
        const DiscountItem(
          id: 'disc-1',
          name: 'Promo Kopi',
          isPercent: true,
          value: 10,
          restrictToProducts: true,
          productIds: ['prod-1'],
        ),
      );
      await repos.transactions.create(
        TransactionRecord(
          id: 'trx-1',
          invoice: 'INV-001',
          items: [CartItem(product: product, qty: 2)],
          paid: 30000,
          method: 'Cash',
          createdAt: DateTime(2027, 1, 2, 10),
        ),
        adjustStock: true,
      );

      final controller = SyncController(
        auth: auth,
        repositories: repos,
        api: syncApi,
        connectivity: connectivity,
        maxOpsPerChunk: 3,
      );
      addTearDown(controller.dispose);

      final result = await controller.syncNow(manual: true);
      expect(result.success, isTrue);
      expect(syncApi.pushBatches.length, greaterThanOrEqualTo(3));

      final pushedOps = [for (final batch in syncApi.pushBatches) ...batch];
      expect(
        pushedOps.any((op) => op.entityId == 'db_initialized_v1'),
        isFalse,
      );
      expect(pushedOps.any((op) => op.entityType == 'product_variants'), isTrue);
      expect(
        pushedOps.any((op) => op.entityType == 'product_wholesales'),
        isTrue,
      );
      expect(pushedOps.any((op) => op.entityType == 'product_options'), isTrue);
      expect(
        pushedOps.any((op) => op.entityType == 'transaction_items'),
        isTrue,
      );
      expect(
        pushedOps.any((op) => op.entityType == 'transaction_payments'),
        isTrue,
      );
      final discOp = pushedOps.firstWhere((op) => op.entityType == 'discounts');
      expect(discOp.payload['product_ids'], ['prod-1']);

      expect(await SyncOutboxMapper.countPending(db), 0);
      expect(controller.pendingCount, 0);
      expect(controller.lastSyncedAt, isNotNull);
      expect(controller.status, SyncDisplayStatus.synced);
    });

    test('applies paginated pull into SQLite without writing outbox and reloads state', () async {
      var reloadCount = 0;
      syncApi.onPull = (since, cursor, limit) async {
        if (cursor == null) {
          return SyncPullResponse(
            changes: const [
              SyncPullChange(
                entityType: 'categories',
                entityId: 'c-remote',
                serverUpdatedAt: 2000,
                deleted: false,
                data: {
                  'id': 'c-remote',
                  'name': 'Snack',
                  'color_value': 0xFF112233,
                  'sort_order': 0,
                  'updated_at': 2000,
                },
              ),
              SyncPullChange(
                entityType: 'products',
                entityId: 'p-remote',
                serverUpdatedAt: 2001,
                deleted: false,
                data: {
                  'id': 'p-remote',
                  'name': 'Keripik',
                  'category_id': 'c-remote',
                  'sales_price': 12000,
                  'stock': 8,
                  'unlimited': 0,
                  'updated_at': 2001,
                },
              ),
            ],
            hasMore: true,
            nextCursor: 'page-2',
            nextSince: null,
            serverTime: 2005,
          );
        }
        return SyncPullResponse(
          changes: const [
            SyncPullChange(
              entityType: 'transactions',
              entityId: 't-remote',
              serverUpdatedAt: 2002,
              deleted: false,
              data: {
                'id': 't-remote',
                'invoice': 'INV-R1',
                'type': 'INCOME',
                'status': 'LUNAS',
                'total': 12000,
                'paid': 12000,
                'created_at': 2002,
                'updated_at': 2002,
              },
            ),
            SyncPullChange(
              entityType: 'transaction_items',
              entityId: 'ti-remote',
              serverUpdatedAt: 2003,
              deleted: false,
              data: {
                'id': 'ti-remote',
                'transaction_id': 't-remote',
                'product_id': 'p-remote',
                'product_name': 'Keripik',
                'unit_price': 12000,
                'qty': 1,
                'subtotal': 12000,
              },
            ),
          ],
          hasMore: false,
          nextCursor: null,
          nextSince: 2003,
          serverTime: 2006,
        );
      };

      final controller = SyncController(
        auth: auth,
        repositories: repos,
        api: syncApi,
        connectivity: connectivity,
        onRemoteDataApplied: () async {
          reloadCount += 1;
        },
      );
      addTearDown(controller.dispose);

      final result = await controller.syncNow(manual: true);
      expect(result.success, isTrue);
      expect(result.pulledCount, 4);
      expect(reloadCount, 1);
      expect(syncApi.pullCalls, hasLength(2));
      expect(
        (await repos.categories.getAll()).firstWhere((c) => c.id == 'c-remote').name,
        'Snack',
      );
      expect((await repos.products.getById('p-remote'))?.stock, 8);
      expect((await repos.transactions.getById('t-remote'))?.invoice, 'INV-R1');
      // Pulling must NOT enqueue anything back into sync_outbox.
      expect(await SyncOutboxMapper.countPending(db), 0);
      expect(
        await repos.settings.getInt('__sync_last_since_${auth.store!.id}'),
        2003,
      );
    });

    test('converges stock from remote even when local updatedAt is newer', () async {
      await repos.products.upsert(
        const Product(
          id: 'p-stk',
          name: 'Gula',
          sku: 'GULA-1',
          category: 'Tanpa Kategori',
          price: 15000,
          stock: 10,
          trackStock: true,
        ),
        recordOutbox: false,
      );
      final localBefore = await repos.products.getById('p-stk');
      expect(localBefore?.stock, 10);

      await SyncPullApplier.applyChanges(db, const [
        SyncPullChange(
          entityType: 'products',
          entityId: 'p-stk',
          serverUpdatedAt: 9999999999999,
          deleted: false,
          data: {
            'id': 'p-stk',
            'name': 'Gula Lama',
            'sales_price': 10000,
            'stock': 7,
            'unlimited': 0,
            'updated_at': 1000, // older than local updatedAt
          },
        ),
      ]);

      final localAfter = await repos.products.getById('p-stk');
      // Metadata stays local (LWW), stock converges to authoritative 7.
      expect(localAfter?.name, 'Gula');
      expect(localAfter?.price, 15000);
      expect(localAfter?.stock, 7);
    });

    test('offline skips sync, auto-syncs on reconnect, handles retry & 401', () async {
      connectivity.setOnline(false);
      await repos.customers.upsert(const Customer(id: 'cu-1', name: 'Budi'));

      final controller = SyncController(
        auth: auth,
        repositories: repos,
        api: syncApi,
        connectivity: connectivity,
        pollInterval: Duration.zero,
        retryBackoff: const [Duration(milliseconds: 20)],
      );
      addTearDown(controller.dispose);

      await controller.startAutoSync();
      expect(controller.status, SyncDisplayStatus.offline);
      expect(controller.pendingCount, 1);
      expect(syncApi.pushBatches, isEmpty);

      // Reconnect -> triggers automatic sync
      connectivity.setOnline(true);
      await Future<void>.delayed(const Duration(milliseconds: 80));
      expect(syncApi.pushBatches, hasLength(1));
      expect(await SyncOutboxMapper.countPending(db), 0);
      expect(controller.status, SyncDisplayStatus.synced);

      // Transient network error -> increments failures and retries via backoff
      var attempts = 0;
      syncApi.onPull = (since, cursor, limit) async {
        attempts += 1;
        if (attempts == 1) {
          throw const CloudApiException('Timeout', code: 'NETWORK_ERROR');
        }
        return SyncPullResponse(
          changes: const [],
          hasMore: false,
          nextCursor: null,
          nextSince: since,
          serverTime: 9000,
        );
      };
      final failed = await controller.syncNow(manual: true);
      expect(failed.success, isFalse);
      expect(controller.status, SyncDisplayStatus.error);
      expect(controller.consecutiveFailures, 1);

      await Future<void>.delayed(const Duration(milliseconds: 80));
      expect(attempts, greaterThanOrEqualTo(2));
      expect(controller.consecutiveFailures, 0);
      expect(controller.status, SyncDisplayStatus.synced);

      // 401 unauthorized -> clears session via handleUnauthorized
      syncApi.onPull = (since, cursor, limit) async {
        throw const CloudApiException(
          'Token dicabut',
          code: 'UNAUTHORIZED',
          status: 401,
        );
      };
      await controller.syncNow(manual: true);
      expect(auth.isSignedIn, isFalse);
      expect(controller.status, SyncDisplayStatus.notSignedIn);
    });

    test('marks PARENT_NOT_FOUND for retry and FORBIDDEN_ENTITY as FAILED', () async {
      await repos.customers.upsert(const Customer(id: 'cu-retry', name: 'A'));
      await repos.customers.upsert(const Customer(id: 'cu-fail', name: 'B'));

      syncApi.onPush = (ops) async {
        return SyncPushResponse(
          serverTime: 10000,
          applied: 0,
          skipped: 0,
          duplicates: 0,
          rejected: ops.length,
          results: [
            for (final op in ops)
              SyncPushOpResult(
                opId: op.opId,
                status: 'rejected',
                reason: op.entityId == 'cu-retry'
                    ? 'PARENT_NOT_FOUND'
                    : 'FORBIDDEN_ENTITY',
              ),
          ],
        );
      };

      final controller = SyncController(
        auth: auth,
        repositories: repos,
        api: syncApi,
        connectivity: connectivity,
      );
      addTearDown(controller.dispose);

      await controller.syncNow(manual: true);
      final rows = await db.select(db.syncOutbox).get();
      final retryRow = rows.firstWhere((r) => r.entityId == 'cu-retry');
      final failRow = rows.firstWhere((r) => r.entityId == 'cu-fail');
      expect(retryRow.status, 'PENDING');
      expect(retryRow.retryCount, 1);
      expect(retryRow.lastError, 'PARENT_NOT_FOUND');
      expect(failRow.status, 'FAILED');
      expect(failRow.lastError, 'FORBIDDEN_ENTITY');
    });
  });
}
