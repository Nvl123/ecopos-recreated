import 'dart:async';

import 'package:flutter/foundation.dart';

import '../cloud/cloud_auth_api.dart';
import '../cloud/cloud_auth_controller.dart';
import '../repositories/repositories.dart';
import 'cloud_sync_api.dart';
import 'connectivity_monitor.dart';
import 'sync_models.dart';
import 'sync_outbox_mapper.dart';
import 'sync_pull_applier.dart';

/// Near-realtime sync engine (Opsi 1):
/// - Push debounced whenever local repositories write to `sync_outbox`
/// - Pull on app open, resume, light periodic polling, and manual refresh
/// - Exponential retry backoff on transient network/server errors
class SyncController extends ChangeNotifier {
  SyncController({
    required this._auth,
    EcoRepositories? repositories,
    CloudSyncApi? api,
    ConnectivityMonitor? connectivity,
    this._onRemoteDataApplied,
    this._onBeforePush,
    this.pushDebounce = const Duration(milliseconds: 1500),
    this.pollInterval = const Duration(seconds: 45),
    this.retryBackoff = const [
      Duration(seconds: 5),
      Duration(seconds: 10),
      Duration(seconds: 20),
      Duration(seconds: 40),
      Duration(seconds: 120),
    ],
    this.maxOpsPerChunk = 250,
    this.pullPageLimit = 500,
  }) : _repos = repositories,
       _api = api ?? CloudSyncApi(),
       _ownsApi = api == null,
       _connectivity = connectivity ?? PluginConnectivityMonitor(),
       _ownsConnectivity = connectivity == null {
    _lastStoreId = _auth.store?.id;
    _auth.addListener(_handleAuthChanged);
  }

  final CloudAuthController _auth;
  final EcoRepositories? _repos;
  final CloudSyncApi _api;
  final bool _ownsApi;
  final ConnectivityMonitor _connectivity;
  final bool _ownsConnectivity;
  final Future<void> Function()? _onRemoteDataApplied;
  final Future<int> Function(EcoRepositories repos)? _onBeforePush;

  final Duration pushDebounce;
  final Duration pollInterval;
  final List<Duration> retryBackoff;
  final int maxOpsPerChunk;
  final int pullPageLimit;

  StreamSubscription<bool>? _connectivitySub;
  Timer? _debounceTimer;
  Timer? _pollTimer;
  Timer? _retryTimer;

  bool _autoSyncActive = false;
  bool _isOnline = true;
  bool _isSyncing = false;
  bool _rerunRequested = false;
  bool _disposed = false;
  int _pendingCount = 0;
  int _consecutiveFailures = 0;
  DateTime? _lastSyncedAt;
  String? _lastError;
  String? _lastStoreId;

  bool get isOnline => _isOnline;
  bool get isSyncing => _isSyncing;
  int get pendingCount => _pendingCount;
  DateTime? get lastSyncedAt => _lastSyncedAt;
  String? get lastError => _lastError;
  int get consecutiveFailures => _consecutiveFailures;

  SyncDisplayStatus get status {
    if (!_auth.isSignedIn) return SyncDisplayStatus.notSignedIn;
    if (!_isOnline) return SyncDisplayStatus.offline;
    if (_isSyncing) return SyncDisplayStatus.syncing;
    if (_lastError != null) return SyncDisplayStatus.error;
    if (_pendingCount > 0) return SyncDisplayStatus.pending;
    return SyncDisplayStatus.synced;
  }

  String get statusLabel {
    switch (status) {
      case SyncDisplayStatus.notSignedIn:
        return 'Lokal';
      case SyncDisplayStatus.offline:
        return _pendingCount > 0 ? 'Offline ($_pendingCount)' : 'Offline';
      case SyncDisplayStatus.syncing:
        return 'Menyinkronkan...';
      case SyncDisplayStatus.pending:
        return 'Menunggu ($_pendingCount)';
      case SyncDisplayStatus.synced:
        return 'Tersinkron';
      case SyncDisplayStatus.error:
        return 'Gagal Sync';
    }
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  static String _lastSinceKey(String storeId) => '__sync_last_since_$storeId';
  static String _lastAtKey(String storeId) => '__sync_last_at_$storeId';

  void _handleAuthChanged() {
    final nextStoreId = _auth.store?.id;
    if (nextStoreId == _lastStoreId) return;
    _lastStoreId = nextStoreId;

    _debounceTimer?.cancel();
    _retryTimer?.cancel();
    _consecutiveFailures = 0;
    _lastError = null;
    _lastSyncedAt = null;

    if (nextStoreId == null) {
      unawaited(refreshPendingCount());
      _notify();
      return;
    }

    unawaited(_loadMetadataAndMaybeSync(nextStoreId));
    _notify();
  }

  Future<void> _loadMetadataAndMaybeSync(String storeId) async {
    await _loadStoreSyncMetadata(storeId);
    await refreshPendingCount();
    if (_autoSyncActive && _auth.isSignedIn && !_disposed) {
      await syncNow();
    }
  }

  Future<void> _loadStoreSyncMetadata(String storeId) async {
    final repos = _repos;
    if (repos == null) return;
    final rawAt = await repos.settings.getInt(_lastAtKey(storeId));
    if (rawAt != null && rawAt > 0) {
      _lastSyncedAt = DateTime.fromMillisecondsSinceEpoch(rawAt);
    }
    _notify();
  }

  Future<void> refreshPendingCount() async {
    final repos = _repos;
    if (repos == null) return;
    try {
      final count = await SyncOutboxMapper.countPending(repos.db);
      if (count != _pendingCount) {
        _pendingCount = count;
        _notify();
      }
    } catch (_) {
      // Ignore closed-DB reads during teardown.
    }
  }

  /// Starts connectivity observation, periodic polling, and triggers an
  /// initial sync if a store account session is active.
  Future<void> startAutoSync() async {
    if (_disposed) return;
    _autoSyncActive = true;

    final storeId = _auth.store?.id;
    if (storeId != null) {
      await _loadStoreSyncMetadata(storeId);
    }
    await refreshPendingCount();

    _isOnline = await _connectivity.isOnline();
    _connectivitySub ??= _connectivity.onStatusChange.listen((online) {
      final wasOffline = !_isOnline;
      _isOnline = online;
      _notify();
      if (online && wasOffline && _autoSyncActive && _auth.isSignedIn) {
        _retryTimer?.cancel();
        unawaited(syncNow());
      } else if (!online) {
        _retryTimer?.cancel();
      }
    });

    _startPollTimer();
    _notify();

    if (_auth.isSignedIn && _isOnline) {
      await syncNow();
    }
  }

  /// Pauses periodic polling & retry timers (e.g. when app enters background).
  void stopAutoSync() {
    _autoSyncActive = false;
    _pollTimer?.cancel();
    _pollTimer = null;
    _retryTimer?.cancel();
    _retryTimer = null;
    _debounceTimer?.cancel();
    _debounceTimer = null;
  }

  /// Restarts polling and pulls fresh changes when app returns to foreground.
  void onAppResumed() {
    if (_disposed) return;
    unawaited(startAutoSync());
  }

  /// Called after a local SQLite mutation completes. Refreshes pending count
  /// and schedules a debounced push when signed in & auto-sync is active.
  void notifyLocalChange() {
    if (_disposed) return;
    unawaited(refreshPendingCount());
    if (!_autoSyncActive || !_auth.isSignedIn || !_isOnline) return;
    _debounceTimer?.cancel();
    _debounceTimer = Timer(pushDebounce, () {
      if (!_disposed && _autoSyncActive && _auth.isSignedIn && _isOnline) {
        unawaited(syncNow());
      }
    });
  }

  void _startPollTimer() {
    _pollTimer?.cancel();
    if (pollInterval <= Duration.zero) return;
    _pollTimer = Timer.periodic(pollInterval, (_) {
      if (!_disposed && _autoSyncActive && _auth.isSignedIn && _isOnline) {
        unawaited(syncNow());
      }
    });
  }

  void _scheduleRetry() {
    if (!_autoSyncActive || !_auth.isSignedIn || !_isOnline || _disposed) {
      return;
    }
    if (retryBackoff.isEmpty) return;
    _retryTimer?.cancel();
    final index = (_consecutiveFailures - 1).clamp(0, retryBackoff.length - 1);
    _retryTimer = Timer(retryBackoff[index], () {
      if (!_disposed && _autoSyncActive && _auth.isSignedIn && _isOnline) {
        unawaited(syncNow());
      }
    });
  }

  /// Runs a full Push → Pull sync cycle with a single-flight guard.
  Future<SyncRunResult> syncNow({bool manual = false}) async {
    if (_disposed) {
      return const SyncRunResult(success: false);
    }
    if (_isSyncing) {
      _rerunRequested = true;
      return const SyncRunResult(success: true);
    }

    final repos = _repos;
    final session = _auth.session;
    if (repos == null || session == null) {
      await refreshPendingCount();
      return const SyncRunResult(success: false);
    }

    if (manual) {
      _retryTimer?.cancel();
    }
    _debounceTimer?.cancel();

    final online = await _connectivity.isOnline();
    if (_isOnline != online) {
      _isOnline = online;
      _notify();
    }
    if (!online) {
      await refreshPendingCount();
      return const SyncRunResult(
        success: false,
        errorMessage: 'Tidak ada koneksi internet.',
      );
    }

    _isSyncing = true;
    _lastError = null;
    _notify();

    var pushedCount = 0;
    var pulledCount = 0;
    String? errorMessage;

    try {
      final uploadedMediaCount = await _onBeforePush?.call(repos) ?? 0;
      pushedCount = await _pushAllPending(
        repos: repos,
        token: session.token,
        deviceId: session.device.id,
      );
      pulledCount = await _pullAllChanges(
        repos: repos,
        token: session.token,
        storeId: session.store.id,
      );

      final now = DateTime.now();
      _lastSyncedAt = now;
      _consecutiveFailures = 0;
      _lastError = null;
      await repos.settings.setValue(
        _lastAtKey(session.store.id),
        now.millisecondsSinceEpoch,
        recordOutbox: false,
      );
      if (pulledCount > 0 || uploadedMediaCount > 0) {
        await _onRemoteDataApplied?.call();
      }
    } on CloudApiException catch (error) {
      errorMessage = error.message;
      if (error.isUnauthorized) {
        _retryTimer?.cancel();
        _consecutiveFailures = 0;
        _lastError = null;
        await _auth.handleUnauthorized();
      } else {
        _lastError = error.message;
        _consecutiveFailures += 1;
        _scheduleRetry();
      }
    } catch (_) {
      errorMessage = 'Sinkronisasi gagal. Coba lagi nanti.';
      _lastError = errorMessage;
      _consecutiveFailures += 1;
      _scheduleRetry();
    } finally {
      _isSyncing = false;
      await refreshPendingCount();
      _notify();
    }

    if (_rerunRequested && !_disposed && _auth.isSignedIn && _isOnline) {
      _rerunRequested = false;
      if (errorMessage == null) {
        return syncNow();
      }
    } else {
      _rerunRequested = false;
    }

    return SyncRunResult(
      success: errorMessage == null,
      pushedCount: pushedCount,
      pulledCount: pulledCount,
      errorMessage: errorMessage,
    );
  }

  Future<int> _pushAllPending({
    required EcoRepositories repos,
    required String token,
    required String deviceId,
  }) async {
    var totalPushed = 0;
    final deferredInCycle = <String>{};

    while (!_disposed) {
      final fetched = await SyncOutboxMapper.getPendingRows(repos.db, limit: 200);
      final rows = fetched
          .where((row) => !deferredInCycle.contains(row.id))
          .toList(growable: false);
      if (rows.isEmpty) break;

      final localOnlyIds = <String>[];
      final expansions = <OutboxExpansion>[];

      for (final row in rows) {
        final expansion = await SyncOutboxMapper.expandOutboxRow(
          repos.db,
          row,
          deviceId: deviceId,
        );
        if (expansion.ops.isEmpty) {
          localOnlyIds.add(row.id);
        } else {
          expansions.add(expansion);
        }
      }

      if (localOnlyIds.isNotEmpty) {
        await SyncOutboxMapper.markSent(repos.db, localOnlyIds);
      }

      if (expansions.isEmpty) {
        continue;
      }

      final chunks = SyncOutboxMapper.chunkExpansions(
        expansions,
        maxOpsPerChunk: maxOpsPerChunk,
      );
      var sentAny = false;

      for (final chunk in chunks) {
        final ops = [for (final exp in chunk) ...exp.ops];
        final response = await _api.push(token: token, ops: ops);
        final resultsByOpId = {
          for (final res in response.results) res.opId: res,
        };

        final completedIds = <String>[];
        for (final exp in chunk) {
          final statuses = exp.ops
              .map((op) => resultsByOpId[op.opId])
              .whereType<SyncPushOpResult>()
              .toList(growable: false);

          final hasMissingResult = statuses.length < exp.ops.length;
          final rejected = statuses.where((r) => r.status == 'rejected');

          if (rejected.isEmpty && !hasMissingResult) {
            completedIds.add(exp.outboxRow.id);
            sentAny = true;
            totalPushed += 1;
            continue;
          }

          final hasRetryable = hasMissingResult ||
              rejected.any((r) => r.reason == 'PARENT_NOT_FOUND');
          if (hasRetryable) {
            final reason = rejected
                .map((r) => r.reason)
                .whereType<String>()
                .firstOrNull;
            await SyncOutboxMapper.markRetry(
              repos.db,
              exp.outboxRow.id,
              reason ?? 'RETRY_LATER',
            );
            deferredInCycle.add(exp.outboxRow.id);
          } else {
            final reason = rejected
                .map((r) => r.reason)
                .whereType<String>()
                .firstOrNull;
            await SyncOutboxMapper.markFailed(
              repos.db,
              exp.outboxRow.id,
              reason ?? 'REJECTED',
            );
            sentAny = true;
          }
        }

        if (completedIds.isNotEmpty) {
          await SyncOutboxMapper.markSent(repos.db, completedIds);
        }
      }

      // Stop looping if every remaining row is waiting on retry (e.g. parent
      // missing) so we don't spin endlessly on a single sync cycle.
      if (!sentAny) break;
    }

    return totalPushed;
  }

  Future<int> _pullAllChanges({
    required EcoRepositories repos,
    required String token,
    required String storeId,
  }) async {
    final sinceKey = _lastSinceKey(storeId);
    final since = await repos.settings.getInt(sinceKey) ?? 0;
    String? cursor;
    var totalPulled = 0;

    while (!_disposed) {
      final page = await _api.pull(
        token: token,
        since: since,
        cursor: cursor,
        limit: pullPageLimit,
      );
      if (page.changes.isNotEmpty) {
        totalPulled += await SyncPullApplier.applyChanges(
          repos.db,
          page.changes,
        );
      }

      if (!page.hasMore || page.nextCursor == null) {
        final nextSince = page.nextSince ?? since;
        if (nextSince >= since) {
          await repos.settings.setValue(
            sinceKey,
            nextSince,
            recordOutbox: false,
          );
        }
        break;
      }
      cursor = page.nextCursor;
    }

    return totalPulled;
  }

  @override
  void dispose() {
    _disposed = true;
    _autoSyncActive = false;
    _debounceTimer?.cancel();
    _pollTimer?.cancel();
    _retryTimer?.cancel();
    unawaited(_connectivitySub?.cancel());
    _auth.removeListener(_handleAuthChanged);
    if (_ownsApi) _api.close();
    if (_ownsConnectivity) _connectivity.dispose();
    super.dispose();
  }
}
