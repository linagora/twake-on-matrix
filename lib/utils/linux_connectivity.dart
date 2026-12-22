import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/utils/platform_infos.dart';

Connectivity createConnectivity() =>
    PlatformInfos.isLinux ? LinuxConnectivity(Connectivity()) : Connectivity();

class LinuxConnectivity implements Connectivity {
  LinuxConnectivity(
    this._networkManager, {
    this.retryEvery = const Duration(seconds: 30),
  });

  final Connectivity _networkManager;
  final Duration retryEvery;

  static const _unknown = [ConnectivityResult.other];

  @override
  Future<List<ConnectivityResult>> checkConnectivity() async =>
      await _askNetworkManager() ?? _unknown;

  @override
  Stream<List<ConnectivityResult>> get onConnectivityChanged =>
      Stream.fromFuture(_askNetworkManager()).asyncExpand(
        (answer) => answer == null
            ? _changesOnceAnswering()
            : _networkManager.onConnectivityChanged,
      );

  Stream<List<ConnectivityResult>> _changesOnceAnswering() =>
      Stream.periodic(retryEvery)
          .asyncMap((_) => _askNetworkManager())
          .expand((answer) => [?answer])
          .take(1)
          .asyncExpand((answer) async* {
            yield answer;
            yield* _networkManager.onConnectivityChanged;
          });

  Future<List<ConnectivityResult>?> _askNetworkManager() async {
    try {
      return await _networkManager.checkConnectivity();
    } catch (e) {
      Logs().w('LinuxConnectivity: NetworkManager does not answer', e);
      return null;
    }
  }
}
