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
  Stream<bool> watchNetworkAvailable() => Rx.defer(() {
    var changed = false;
    final changes = _connectivity.onConnectivityChanged.doOnData(
      (_) => changed = true,
    );
    // A change heard while the check runs is newer than its answer.
    final current = Stream.fromFuture(
      _connectivity.checkConnectivity(),
    ).where((_) => !changed);
    return Rx.merge([changes, current]).map(_hasNetwork);
  });

  @override
  Stream<bool> watchServerReachable() {
    final client = _client;
    if (client == null) return Stream.value(true);
    return Rx.defer(() {
      var reachable = true;
      var misses = syncAnswer(client.onSyncStatus.value) == false ? 1 : 0;
      return client.onSyncStatus.stream
          .map((update) {
            final answer = syncAnswer(update);
            if (answer == true) {
              misses = 0;
              reachable = true;
            } else if (answer == false &&
                ++misses >= _missesBeforeUnreachable) {
              reachable = false;
            }
            return reachable;
          })
          .startWith(reachable);
    });
  }

  // One timeout or 5xx on a flaky network should not make the banner blink.
  static const _missesBeforeUnreachable = 2;

  static bool _hasNetwork(List<ConnectivityResult> results) =>
      results.any((result) => result != ConnectivityResult.none);

  /// `true` when the sync came back, `false` when it could not reach the
  /// server, `null` when it does not tell yet: the SDK sends `processing`
  /// before it knows.
  static bool? syncAnswer(SyncStatusUpdate? update) {
    switch (update?.status) {
      case null:
      case SyncStatus.waitingForResponse:
      case SyncStatus.processing:
        return null;
      case SyncStatus.cleaningUp:
      case SyncStatus.finished:
        return true;
      case SyncStatus.error:
        return _isUnreachable(update!.error?.exception) ? false : null;
    }
  }

  static bool _isUnreachable(Object? exception) =>
      exception is SyncConnectionException ||
      exception is TimeoutException ||
      (exception is MatrixException &&
          (exception.response?.statusCode ?? 0) >= 500);
}
