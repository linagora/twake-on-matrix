import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:matrix/matrix.dart';
import 'package:rxdart/rxdart.dart';
import 'package:twake_chat/data/connection/datasources/connection_datasource.dart';

class ConnectionDatasourceImpl implements ConnectionDatasource {
  const ConnectionDatasourceImpl(this._client, this._connectivity);

  final Client? _client;
  final Connectivity _connectivity;

  @override
  Stream<bool> watchNetworkAvailable() => Stream.fromFuture(
    _connectivity.checkConnectivity(),
  ).concatWith([_connectivity.onConnectivityChanged]).map(_hasNetwork);

  @override
  Stream<bool> watchServerReachable() {
    final client = _client;
    if (client == null) return Stream.value(true);
    return Rx.defer(() {
      var reachable = reachableAfter(client.onSyncStatus.value, true);
      return client.onSyncStatus.stream
          .map((update) => reachable = reachableAfter(update, reachable))
          .startWith(reachable);
    });
  }

  static bool _hasNetwork(List<ConnectivityResult> results) =>
      results.any((result) => result != ConnectivityResult.none);

  /// A request in flight keeps the last answer: only a sync that came back,
  /// or one that could not reach the server, changes it.
  static bool reachableAfter(SyncStatusUpdate? update, bool previous) {
    if (update == null) return previous;
    switch (update.status) {
      case SyncStatus.waitingForResponse:
        return previous;
      case SyncStatus.processing:
      case SyncStatus.cleaningUp:
      case SyncStatus.finished:
        return true;
      case SyncStatus.error:
        return _isUnreachable(update.error?.exception) ? false : previous;
    }
  }

  static bool _isUnreachable(Object? exception) =>
      exception is SyncConnectionException ||
      exception is TimeoutException ||
      (exception is MatrixException &&
          (exception.response?.statusCode ?? 0) >= 500);
}
