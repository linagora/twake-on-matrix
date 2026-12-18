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
  group('syncAnswer', () {
    test('tells nothing while a sync waits or is checked', () {
      expect(
        ConnectionDatasourceImpl.syncAnswer(
          const SyncStatusUpdate(SyncStatus.waitingForResponse),
        ),
        isNull,
      );
      expect(
        ConnectionDatasourceImpl.syncAnswer(
          const SyncStatusUpdate(SyncStatus.processing),
        ),
        isNull,
      );
    });

    test('a sync that came back reaches the server', () {
      expect(
        ConnectionDatasourceImpl.syncAnswer(
          const SyncStatusUpdate(SyncStatus.finished),
        ),
        isTrue,
      );
    });

    test('a connection error does not reach it', () {
      expect(
        ConnectionDatasourceImpl.syncAnswer(
          _error(SyncConnectionException(Exception('refused'))),
        ),
        isFalse,
      );
    });

    test('a timeout does not reach it', () {
      expect(
        ConnectionDatasourceImpl.syncAnswer(_error(TimeoutException('sync'))),
        isFalse,
      );
    });

    test('a 502 does not reach it, a 403 tells nothing', () {
      expect(
        ConnectionDatasourceImpl.syncAnswer(
          _error(MatrixException(http.Response('{}', 502))),
        ),
        isFalse,
      );
      expect(
        ConnectionDatasourceImpl.syncAnswer(
          _error(MatrixException(http.Response('{}', 403))),
        ),
        isNull,
      );
    });

    test('an error while handling the sync tells nothing', () {
      expect(
        ConnectionDatasourceImpl.syncAnswer(_error(Exception('bad event'))),
        isNull,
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

    test('follows the sync, after a second failure in a row', () async {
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

      expect(values, [true, true, true, true, false, false, false, true]);
    });

    test('a failed sync heard before watching counts as the first', () async {
      final client = MockClient();
      final status = CachedStreamController<SyncStatusUpdate>(
        _error(TimeoutException('sync')),
      );
      when(client.onSyncStatus).thenReturn(status);
      final datasource = ConnectionDatasourceImpl(
        client,
        _FakeConnectivity([ConnectivityResult.wifi]),
      );

      final values = <bool>[];
      final sub = datasource.watchServerReachable().listen(values.add);
      await pumpEventQueue();
      status.add(const SyncStatusUpdate(SyncStatus.waitingForResponse));
      status.add(_error(TimeoutException('sync')));
      await pumpEventQueue();
      await sub.cancel();

      expect(values, [true, true, false]);
    });

    test('one failed sync followed by a good one stays reachable', () async {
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
      status.add(_error(TimeoutException('sync')));
      status.add(const SyncStatusUpdate(SyncStatus.waitingForResponse));
      status.add(const SyncStatusUpdate(SyncStatus.finished));
      status.add(_error(MatrixException(http.Response('{}', 502))));
      await pumpEventQueue();
      await sub.cancel();

      expect(values, everyElement(isTrue));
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
