import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/utils/platform_infos.dart';

Connectivity createConnectivity() =>
    PlatformInfos.isLinux ? LinuxConnectivity(Connectivity()) : Connectivity();

/// `connectivity_plus` asks NetworkManager on Linux and throws where it does
/// not run (systemd-networkd, iwd, WSL): the network is then taken as
/// available, and only the sync tells whether the server answers.
class LinuxConnectivity implements Connectivity {
  LinuxConnectivity(this._networkManager);

  final Connectivity _networkManager;

  static const _unknown = [ConnectivityResult.other];

  @override
  Future<List<ConnectivityResult>> checkConnectivity() async =>
      await _askNetworkManager() ?? _unknown;

  /// Asks once first: the plugin reports a missing NetworkManager as an
  /// uncaught error, not as an error of its stream.
  @override
  Stream<List<ConnectivityResult>> get onConnectivityChanged =>
      Stream.fromFuture(_askNetworkManager()).asyncExpand(
        (answer) => answer == null
            ? const Stream.empty()
            : _networkManager.onConnectivityChanged,
      );

  Future<List<ConnectivityResult>?> _askNetworkManager() async {
    try {
      return await _networkManager.checkConnectivity();
    } on Exception catch (e) {
      Logs().w('LinuxConnectivity: NetworkManager does not answer', e);
      return null;
    }
  }
}
