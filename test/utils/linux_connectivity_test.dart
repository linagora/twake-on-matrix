import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/utils/linux_connectivity.dart';

class _NetworkManager implements Connectivity {
  _NetworkManager({this.failures = 0, Object? failure})
    : failure =
          failure ?? Exception('org.freedesktop.DBus.Error.ServiceUnknown');

  int failures;
  final Object failure;
  var probes = 0;
  var listened = false;
  final changes = StreamController<List<ConnectivityResult>>.broadcast();

  @override
  Future<List<ConnectivityResult>> checkConnectivity() async {
    probes++;
    if (failures > 0) {
      failures--;
      throw failure;
    }
    return [ConnectivityResult.ethernet];
  }

  @override
  Stream<List<ConnectivityResult>> get onConnectivityChanged {
    listened = true;
    return changes.stream;
  }
}

const _retry = Duration(seconds: 1);
const _silent = 1000000;

void main() {
  late List<List<ConnectivityResult>> heard;

  setUp(() => heard = []);

  StreamSubscription<List<ConnectivityResult>> listen(
    _NetworkManager networkManager,
  ) => LinuxConnectivity(
    networkManager,
    retryEvery: _retry,
  ).onConnectivityChanged.listen(heard.add);

  Future<void> wait(WidgetTester tester, int retries) async {
    for (var i = 0; i < retries; i++) {
      await tester.pump(_retry);
      await tester.pump();
    }
  }

  testWidgets('passes on what NetworkManager says', (tester) async {
    final networkManager = _NetworkManager();
    final sub = listen(networkManager);
    await tester.pump();

    networkManager.changes.add([ConnectivityResult.wifi]);
    await tester.pump();
    unawaited(sub.cancel());

    expect(heard, [
      [ConnectivityResult.wifi],
    ]);
    expect(await LinuxConnectivity(networkManager).checkConnectivity(), [
      ConnectivityResult.ethernet,
    ]);
  });

  test('is online without NetworkManager', () async {
    final connectivity = LinuxConnectivity(_NetworkManager(failures: _silent));

    expect(await connectivity.checkConnectivity(), [ConnectivityResult.other]);
  });

  for (final (kind, failure) in [
    ('an exception', Exception('not yet')),
    ('an error', StateError('not yet')),
  ]) {
    testWidgets('a first probe failing with $kind does not silence the '
        'listener', (tester) async {
      final networkManager = _NetworkManager(failures: 1, failure: failure);
      final sub = listen(networkManager);
      await wait(tester, 2);

      networkManager.changes.add([ConnectivityResult.wifi]);
      await tester.pump();
      unawaited(sub.cancel());

      expect(heard, [
        [ConnectivityResult.ethernet],
        [ConnectivityResult.wifi],
      ]);
    });
  }

  testWidgets('does not listen to the plugin while NetworkManager stays '
      'silent', (tester) async {
    final networkManager = _NetworkManager(failures: _silent);
    final sub = listen(networkManager);
    await wait(tester, 5);
    unawaited(sub.cancel());

    expect(networkManager.probes, greaterThan(2));
    expect(networkManager.listened, isFalse);
    expect(heard, isEmpty);
  });

  testWidgets('stops probing once nobody listens', (tester) async {
    final networkManager = _NetworkManager(failures: _silent);
    final sub = listen(networkManager);
    await wait(tester, 2);

    unawaited(sub.cancel());
    await tester.pump();
    final probesAtCancel = networkManager.probes;
    await wait(tester, 5);

    expect(networkManager.probes, probesAtCancel);
  });
}
