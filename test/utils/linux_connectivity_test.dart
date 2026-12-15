import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/utils/linux_connectivity.dart';

class _NetworkManager implements Connectivity {
  final changes = StreamController<List<ConnectivityResult>>.broadcast();

  @override
  Future<List<ConnectivityResult>> checkConnectivity() async => [
    ConnectivityResult.none,
  ];

  @override
  Stream<List<ConnectivityResult>> get onConnectivityChanged => changes.stream;
}

/// What the plugin does without NetworkManager: the check throws, and
/// listening ends in an uncaught error.
class _NoNetworkManager implements Connectivity {
  var listened = false;

  @override
  Future<List<ConnectivityResult>> checkConnectivity() async =>
      throw Exception('org.freedesktop.DBus.Error.ServiceUnknown');

  @override
  Stream<List<ConnectivityResult>> get onConnectivityChanged {
    listened = true;
    return const Stream.empty();
  }
}

void main() {
  test('passes on what NetworkManager says', () async {
    final networkManager = _NetworkManager();
    final connectivity = LinuxConnectivity(networkManager);

    final heard = <List<ConnectivityResult>>[];
    final sub = connectivity.onConnectivityChanged.listen(heard.add);
    await pumpEventQueue();
    networkManager.changes.add([ConnectivityResult.wifi]);
    await pumpEventQueue();
    await sub.cancel();

    expect(await connectivity.checkConnectivity(), [ConnectivityResult.none]);
    expect(heard, [
      [ConnectivityResult.wifi],
    ]);
  });

  test('is online without NetworkManager', () async {
    final connectivity = LinuxConnectivity(_NoNetworkManager());

    expect(await connectivity.checkConnectivity(), [ConnectivityResult.other]);
  });

  test('does not listen to the plugin without NetworkManager', () async {
    final networkManager = _NoNetworkManager();

    expect(
      await LinuxConnectivity(networkManager).onConnectivityChanged.toList(),
      isEmpty,
    );
    expect(networkManager.listened, isFalse);
  });
}
