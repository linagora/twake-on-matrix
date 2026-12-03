import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:matrix/matrix.dart';
import 'package:matrix/src/utils/cached_stream_controller.dart';
import 'package:mockito/annotations.dart';
import 'package:mockito/mockito.dart';
import 'package:twake_chat/data/connection/datasources_impl/connection_datasource_impl.dart';

import 'connection_datasource_impl_test.mocks.dart';

class _FakeConnectivity implements Connectivity {
  _FakeConnectivity(this.current);

  List<ConnectivityResult> current;
  final changes = StreamController<List<ConnectivityResult>>.broadcast();

  @override
  Future<List<ConnectivityResult>> checkConnectivity() async => current;

  @override
  Stream<List<ConnectivityResult>> get onConnectivityChanged => changes.stream;
}

class _SlowConnectivity extends _FakeConnectivity {
  _SlowConnectivity(super.current);

  final check = Completer<List<ConnectivityResult>>();

  @override
  Future<List<ConnectivityResult>> checkConnectivity() => check.future;
}

SyncStatusUpdate _error(Exception exception) =>
    SyncStatusUpdate(SyncStatus.error, error: SdkError(exception: exception));

@GenerateNiceMocks([MockSpec<Client>()])
void main() {
  group('reachableAfter', () {
    const finished = SyncStatusUpdate(SyncStatus.finished);
    const waiting = SyncStatusUpdate(SyncStatus.waitingForResponse);

    test('keeps the last answer while a sync waits', () {
      expect(ConnectionDatasourceImpl.reachableAfter(waiting, false), isFalse);
      expect(ConnectionDatasourceImpl.reachableAfter(waiting, true), isTrue);
    });

    test('keeps the last answer while a response is checked', () {
      const processing = SyncStatusUpdate(SyncStatus.processing);
      expect(
        ConnectionDatasourceImpl.reachableAfter(processing, false),
        isFalse,
      );
      expect(ConnectionDatasourceImpl.reachableAfter(processing, true), isTrue);
    });

    test('a sync that came back reaches the server', () {
      expect(ConnectionDatasourceImpl.reachableAfter(finished, false), isTrue);
    });

    test('a connection error does not reach it', () {
      expect(
        ConnectionDatasourceImpl.reachableAfter(
          _error(SyncConnectionException(Exception('refused'))),
          true,
        ),
        isFalse,
      );
    });

    test('a timeout does not reach it', () {
      expect(
        ConnectionDatasourceImpl.reachableAfter(
          _error(TimeoutException('sync')),
          true,
        ),
        isFalse,
      );
    });

    test('a 502 does not reach it, a 403 did', () {
      expect(
        ConnectionDatasourceImpl.reachableAfter(
          _error(MatrixException(http.Response('{}', 502))),
          true,
        ),
        isFalse,
      );
      expect(
        ConnectionDatasourceImpl.reachableAfter(
          _error(MatrixException(http.Response('{}', 403))),
          true,
        ),
        isTrue,
      );
    });

    test('an error while handling the sync keeps the last answer', () {
      expect(
        ConnectionDatasourceImpl.reachableAfter(
          _error(Exception('bad event')),
          true,
        ),
        isTrue,
      );
    });
  });

  group('watchServerReachable', () {
    test('is reachable without an account', () async {
      final datasource = ConnectionDatasourceImpl(
        null,
        _FakeConnectivity([ConnectivityResult.wifi]),
      );

      expect(await datasource.watchServerReachable().toList(), [true]);
    });

    test('follows the sync of the client', () async {
      final client = MockClient();
      final status = CachedStreamController<SyncStatusUpdate>();
      when(client.onSyncStatus).thenReturn(status);
      final datasource = ConnectionDatasourceImpl(
        client,
        _FakeConnectivity([ConnectivityResult.wifi]),
      );

      final values = <bool>[];
      final sub = datasource.watchServerReachable().listen(values.add);
      await pumpEventQueue();
      status.add(_error(SyncConnectionException(Exception('refused'))));
      status.add(const SyncStatusUpdate(SyncStatus.waitingForResponse));
      status.add(const SyncStatusUpdate(SyncStatus.processing));
      status.add(_error(SyncConnectionException(Exception('refused'))));
      status.add(const SyncStatusUpdate(SyncStatus.waitingForResponse));
      status.add(const SyncStatusUpdate(SyncStatus.processing));
      status.add(const SyncStatusUpdate(SyncStatus.cleaningUp));
      await pumpEventQueue();
      await sub.cancel();

      expect(values, [true, false, false, false, false, false, false, true]);
    });
  });

  group('watchNetworkAvailable', () {
    test('starts from the current network, then follows it', () async {
      final connectivity = _FakeConnectivity([ConnectivityResult.none]);
      final datasource = ConnectionDatasourceImpl(null, connectivity);

      final values = <bool>[];
      final sub = datasource.watchNetworkAvailable().listen(values.add);
      await pumpEventQueue();
      connectivity.changes.add([ConnectivityResult.mobile]);
      connectivity.changes.add([ConnectivityResult.none]);
      await pumpEventQueue();
      await sub.cancel();

      expect(values, [false, true, false]);
    });

    test(
      'a change heard during the first check wins over its answer',
      () async {
        final connectivity = _SlowConnectivity([ConnectivityResult.none]);
        final datasource = ConnectionDatasourceImpl(null, connectivity);

        final values = <bool>[];
        final sub = datasource.watchNetworkAvailable().listen(values.add);
        await pumpEventQueue();
        connectivity.changes.add([ConnectivityResult.wifi]);
        await pumpEventQueue();
        connectivity.check.complete([ConnectivityResult.none]);
        await pumpEventQueue();
        await sub.cancel();

        expect(values, [true]);
      },
    );
  });
}
