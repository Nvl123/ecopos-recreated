import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/services.dart';

/// Abstraction for checking and observing network availability.
abstract interface class ConnectivityMonitor {
  Future<bool> isOnline();
  Stream<bool> get onStatusChange;
  void dispose();
}

/// Real connectivity monitor backed by `connectivity_plus`.
class PluginConnectivityMonitor implements ConnectivityMonitor {
  PluginConnectivityMonitor({Connectivity? connectivity})
    : _connectivity = connectivity ?? Connectivity();

  final Connectivity _connectivity;

  bool _resultsIndicateOnline(List<ConnectivityResult> results) {
    if (results.isEmpty) return false;
    return results.any((result) => result != ConnectivityResult.none);
  }

  @override
  Future<bool> isOnline() async {
    try {
      final results = await _connectivity.checkConnectivity();
      return _resultsIndicateOnline(results);
    } on MissingPluginException {
      return true;
    } on PlatformException {
      return true;
    }
  }

  @override
  Stream<bool> get onStatusChange {
    try {
      return _connectivity.onConnectivityChanged
          .map(_resultsIndicateOnline)
          .distinct();
    } on MissingPluginException {
      return const Stream<bool>.empty();
    } on PlatformException {
      return const Stream<bool>.empty();
    }
  }

  @override
  void dispose() {}
}

/// Configurable in-memory connectivity monitor for tests & fallback usage.
class StaticConnectivityMonitor implements ConnectivityMonitor {
  StaticConnectivityMonitor({bool initialOnline = true})
    : _online = initialOnline;

  bool _online;
  final StreamController<bool> _controller =
      StreamController<bool>.broadcast();

  void setOnline(bool online) {
    if (_online == online) return;
    _online = online;
    if (!_controller.isClosed) {
      _controller.add(online);
    }
  }

  @override
  Future<bool> isOnline() async => _online;

  @override
  Stream<bool> get onStatusChange => _controller.stream;

  @override
  void dispose() {
    unawaited(_controller.close());
  }
}
