import 'dart:convert';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:eco_pos/data/cloud/cloud_auth_controller.dart';
import 'package:eco_pos/data/cloud/session_store.dart';
import 'package:eco_pos/data/local/app_database.dart';
import 'package:eco_pos/data/repositories/repositories.dart';
import 'package:eco_pos/data/sync/cloud_sync_api.dart';
import 'package:eco_pos/data/sync/connectivity_monitor.dart';
import 'package:eco_pos/data/sync/sync_controller.dart';
import 'package:eco_pos/data/sync/sync_models.dart';
import 'package:eco_pos/data/sync/sync_outbox_mapper.dart';
import 'package:eco_pos/models.dart';
import 'package:eco_pos/state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fake_cloud_auth_api.dart';
import 'support/fake_cloud_sync_server.dart';

class _TestDevice {
  _TestDevice._({
    required this.db,
    required this.repos,
    required this.auth,
    required this.connectivity,
    required this.sync,
    required this.state,
  });

  final AppDatabase db;
  final EcoRepositories repos;
  final CloudAuthController auth;
  final StaticConnectivityMonitor connectivity;
  final SyncController sync;
  final EcoState state;

  static Future<_TestDevice> create(
    FakeCloudSyncServer server, {
    required String token,
    required String deviceId,
    required String deviceName,
    String storeId = 'store-1',
  }) async {
    server.registerToken(token, storeId: storeId, deviceId: deviceId);

    final db = AppDatabase.forTesting(NativeDatabase.memory());
    final repos = EcoRepositories(db);
    final auth = CloudAuthController(
      api: FakeCloudAuthApi(),
      sessionStore: InMemorySessionStore(
        jsonEncode(
          sampleCloudSession(
            token: token,
            deviceId: deviceId,
            deviceName: deviceName,
          ).toJson(),
        ),
      ),
    );
    await auth.restoreSession();

    final connectivity = StaticConnectivityMonitor(initialOnline: true);
    late final EcoState appState;
    final sync = SyncController(
      auth: auth,
      repositories: repos,
      api: CloudSyncApi(
        client: server.createHttpClient(),
        baseUrl: 'https://cloud.test',
      ),
      connectivity: connectivity,
      pollInterval: Duration.zero,
      onRemoteDataApplied: () => appState.reloadFromDatabase(),
    );
    appState = EcoState(
      repositories: repos,
      closeDatabaseOnDispose: true,
      auth: auth,
      sync: sync,
    );
    await appState.initialize(seedDemoData: false);
    await sync.startAutoSync();

    return _TestDevice._(
      db: db,
      repos: repos,
      auth: auth,
      connectivity: connectivity,
      sync: sync,
      state: appState,
    );
  }

  Future<void> syncNow() async {
    await state.flushPendingWrites();
    final result = await sync.syncNow(manual: true);
    expect(result.success, isTrue, reason: result.errorMessage);
  }

  Future<void> dispose() async {
    await state.flushPendingWrites();
    connectivity.dispose();
    state.dispose();
    await Future<void>.delayed(Duration.zero);
  }
}

void main() {
  setUpAll(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  });

  group('Multi-device concurrency (2 perangkat)', () {
    late FakeCloudSyncServer server;
    late _TestDevice deviceA;
    late _TestDevice deviceB;

    setUp(() async {
      server = FakeCloudSyncServer();
      deviceA = await _TestDevice.create(
        server,
        token: 'tok-a',
        deviceId: 'dev-a',
        deviceName: 'HP Kasir A',
      );
      deviceB = await _TestDevice.create(
        server,
        token: 'tok-b',
        deviceId: 'dev-b',
        deviceName: 'HP Kasir B',
      );
    });

    tearDown(() async {
      await deviceA.dispose();
      await deviceB.dispose();
    });

    test('transaksi dari HP A muncul di HP B tanpa duplikasi', () async {
      deviceA.state.addCategory('Sembako', const Color(0xFF00AA00));
      const product = Product(
        id: 'p-gula',
        name: 'Gula 1kg',
        sku: 'GULA-1',
        category: 'Sembako',
        price: 15000,
        costPrice: 11000,
        stock: 10,
        trackStock: true,
      );
      deviceA.state.addProduct(product);
      deviceA.state.addToCart(product, qty: 2);
      final trxA = deviceA.state.addTransaction(
        paid: 30000,
        method: 'Cash',
        note: 'Beli gula',
        printNote: true,
        customer: 'Tidak ada',
      );
      await deviceA.syncNow();

      await deviceB.syncNow();
      expect(deviceB.state.products.single.name, 'Gula 1kg');
      expect(deviceB.state.products.single.stock, 8);
      expect(deviceB.state.transactions, hasLength(1));
      final trxB = deviceB.state.transactions.single;
      expect(trxB.id, trxA.id);
      expect(trxB.invoice, trxA.invoice);
      expect(trxB.total, 30000);
      expect(trxB.items.single.qty, 2);
      expect(deviceB.state.paymentsFor(trxB.id).single.amount, 30000);

      // Re-sync kedua perangkat tidak menggandakan transaksi maupun movement.
      await deviceA.syncNow();
      await deviceB.syncNow();
      expect(deviceA.state.transactions, hasLength(1));
      expect(deviceB.state.transactions, hasLength(1));
      expect(deviceA.state.products.single.stock, 8);
      expect(deviceB.state.products.single.stock, 8);
      expect(await deviceB.repos.products.getStockMovements('p-gula'), hasLength(1));
    });

    test('penjualan offline simultan HP A & HP B menghasilkan stok akhir tepat (10 - 2 - 1 = 7)', () async {
      const product = Product(
        id: 'p-gula',
        name: 'Gula 1kg',
        sku: 'GULA-1',
        category: 'Tanpa Kategori',
        price: 15000,
        stock: 10,
        trackStock: true,
      );
      deviceA.state.addProduct(product);
      await deviceA.syncNow();
      await deviceB.syncNow();
      expect(deviceA.state.products.single.stock, 10);
      expect(deviceB.state.products.single.stock, 10);

      // Kedua perangkat offline bersamaan.
      deviceA.connectivity.setOnline(false);
      deviceB.connectivity.setOnline(false);

      deviceA.state.addToCart(product, qty: 2);
      final trxA = deviceA.state.addTransaction(
        paid: 30000,
        method: 'Cash',
        note: 'Offline A',
        printNote: true,
        customer: 'Tidak ada',
      );
      deviceB.state.addToCart(product, qty: 1);
      final trxB = deviceB.state.addTransaction(
        paid: 15000,
        method: 'Cash',
        note: 'Offline B',
        printNote: true,
        customer: 'Tidak ada',
      );
      await deviceA.state.flushPendingWrites();
      await deviceB.state.flushPendingWrites();

      expect(deviceA.state.products.single.stock, 8);
      expect(deviceB.state.products.single.stock, 9);
      expect(deviceA.sync.status, SyncDisplayStatus.offline);
      expect(deviceB.sync.status, SyncDisplayStatus.offline);
      expect(deviceA.sync.pendingCount, greaterThan(0));
      expect(deviceB.sync.pendingCount, greaterThan(0));

      // Keduanya kembali online dan sinkronisasi.
      deviceA.connectivity.setOnline(true);
      deviceB.connectivity.setOnline(true);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      await deviceA.syncNow();
      await deviceB.syncNow();
      await deviceA.syncNow();

      expect(deviceA.state.products.single.stock, 7);
      expect(deviceB.state.products.single.stock, 7);
      expect(deviceA.state.transactions.map((t) => t.id).toSet(), {trxA.id, trxB.id});
      expect(deviceB.state.transactions.map((t) => t.id).toSet(), {trxA.id, trxB.id});
      expect(await SyncOutboxMapper.countPending(deviceA.db), 0);
      expect(await SyncOutboxMapper.countPending(deviceB.db), 0);

      final movesA = await deviceA.repos.products.getStockMovements('p-gula');
      expect(movesA, hasLength(2));
      expect(movesA.fold<double>(0, (sum, m) => sum + m.delta), -3);
    });

    test('edit harga offline di HP A + penjualan offline di HP B tidak menimpa stok', () async {
      const product = Product(
        id: 'p-kopi',
        name: 'Kopi',
        sku: 'KP-1',
        category: 'Tanpa Kategori',
        price: 15000,
        stock: 10,
        trackStock: true,
      );
      deviceA.state.addProduct(product);
      await deviceA.syncNow();
      await deviceB.syncNow();

      deviceA.connectivity.setOnline(false);
      deviceB.connectivity.setOnline(false);

      // HP A ubah harga dengan stok lokal basi (10).
      deviceA.state.updateProduct(product.copyWith(price: 18000, stock: 10));
      // HP B menjual 3 pcs.
      deviceB.state.addToCart(product, qty: 3);
      deviceB.state.addTransaction(
        paid: 45000,
        method: 'Cash',
        note: 'Jual offline B',
        printNote: true,
        customer: 'Tidak ada',
      );
      await deviceA.state.flushPendingWrites();
      await deviceB.state.flushPendingWrites();

      deviceB.connectivity.setOnline(true);
      await Future<void>.delayed(const Duration(milliseconds: 30));
      await deviceB.syncNow();
      deviceA.connectivity.setOnline(true);
      await Future<void>.delayed(const Duration(milliseconds: 30));
      await deviceA.syncNow();
      await deviceB.syncNow();

      expect(deviceA.state.products.single.price, 18000);
      expect(deviceA.state.products.single.stock, 7);
      expect(deviceB.state.products.single.price, 18000);
      expect(deviceB.state.products.single.stock, 7);
    });

    test('kasbon/pelunasan lintas perangkat dan pembatalan dengan restock', () async {
      const product = Product(
        id: 'p-beras',
        name: 'Beras 5kg',
        sku: 'BR-5',
        category: 'Tanpa Kategori',
        price: 50000,
        stock: 10,
        trackStock: true,
      );
      deviceA.state.addProduct(product);
      deviceA.state.addToCart(product, qty: 1);
      final kasbon = deviceA.state.addTransaction(
        paid: 20000,
        method: 'Cash',
        note: 'DP kasbon',
        printNote: true,
        customer: 'Pak Budi',
      );
      await deviceA.syncNow();

      await deviceB.syncNow();
      final kasbonB = deviceB.state.transactionById(kasbon.id)!;
      expect(kasbonB.status, 'BELUM LUNAS');
      expect(kasbonB.paid, 20000);

      deviceB.state.addTransactionPayment(
        kasbon.id,
        amount: 30000,
        method: 'Transfer',
        note: 'Pelunasan di B',
      );
      await deviceB.syncNow();

      await deviceA.syncNow();
      final kasbonA = deviceA.state.transactionById(kasbon.id)!;
      expect(kasbonA.status, 'LUNAS');
      expect(kasbonA.paid, 50000);
      expect(deviceA.state.paymentsFor(kasbon.id), hasLength(2));

      // HP B menjual 2 pcs lalu membatalkannya (restock otomatis).
      deviceB.state.addToCart(deviceB.state.products.single, qty: 2);
      final saleToCancel = deviceB.state.addTransaction(
        paid: 100000,
        method: 'Cash',
        note: 'Salah input',
        printNote: true,
        customer: 'Tidak ada',
      );
      await deviceB.syncNow();
      await deviceA.syncNow();
      expect(deviceA.state.products.single.stock, 7);

      deviceB.state.cancelTransaction(saleToCancel.id);
      await deviceB.syncNow();
      await deviceA.syncNow();
      expect(deviceA.state.transactionById(saleToCancel.id)?.status, 'DIBATALKAN');
      expect(deviceB.state.transactionById(saleToCancel.id)?.status, 'DIBATALKAN');
      expect(deviceA.state.products.single.stock, 9);
      expect(deviceB.state.products.single.stock, 9);
    });

    test('penjualan offline simultan pada produk bervarian menghasilkan stok varian tepat', () async {
      const variant = ProductVariant(
        id: 'v-besar',
        name: 'Besar',
        price: 25000,
        stock: 5,
        trackStock: true,
      );
      const product = Product(
        id: 'p-minum',
        name: 'Teh',
        sku: 'TEH-1',
        category: 'Tanpa Kategori',
        price: 20000,
        hasVariants: true,
        trackStock: true,
        variants: [variant],
      );
      deviceA.state.addProduct(product);
      await deviceA.syncNow();
      await deviceB.syncNow();

      deviceA.connectivity.setOnline(false);
      deviceB.connectivity.setOnline(false);

      deviceA.state.addToCart(product, variant: variant, qty: 2);
      deviceA.state.addTransaction(
        paid: 50000,
        method: 'Cash',
        note: 'Varian A',
        printNote: true,
        customer: 'Tidak ada',
      );
      deviceB.state.addToCart(product, variant: variant, qty: 1);
      deviceB.state.addTransaction(
        paid: 25000,
        method: 'Cash',
        note: 'Varian B',
        printNote: true,
        customer: 'Tidak ada',
      );
      await deviceA.state.flushPendingWrites();
      await deviceB.state.flushPendingWrites();

      deviceA.connectivity.setOnline(true);
      deviceB.connectivity.setOnline(true);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      await deviceA.syncNow();
      await deviceB.syncNow();
      await deviceA.syncNow();

      expect(deviceA.state.products.single.variants.single.stock, 2);
      expect(deviceB.state.products.single.variants.single.stock, 2);
    });
  });
}
