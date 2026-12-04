import 'package:rxdart/rxdart.dart';
import 'package:twake_chat/domain/connection/entities/connection_loss.dart';
import 'package:twake_chat/domain/connection/repositories/connection_repository.dart';

class WatchConnectionLossUseCase {
  const WatchConnectionLossUseCase(this._repository);

  final ConnectionRepository _repository;

  /// Emits what the app lost now and on every change; a missing network wins
  /// over a server that does not answer, since it explains it.
  Stream<ConnectionLoss> execute() => Rx.combineLatest2(
    _repository.watchNetworkAvailable(),
    _repository.watchServerReachable(),
    (bool hasNetwork, bool serverReachable) => !hasNetwork
        ? ConnectionLoss.network
        : serverReachable
        ? ConnectionLoss.none
        : ConnectionLoss.server,
  ).distinct();
}
