import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/domain/connection/entities/connection_loss.dart';
import 'package:twake_chat/domain/connection/repositories/connection_repository.dart';
import 'package:twake_chat/domain/connection/usecases/watch_connection_loss_usecase.dart';

class _FakeRepository implements ConnectionRepository {
  final network = StreamController<bool>();
  final server = StreamController<bool>();

  @override
  Stream<bool> watchNetworkAvailable() => network.stream;

  @override
  Stream<bool> watchServerReachable() => server.stream;
}

void main() {
  test('tells the network first, then the server, once per change', () async {
    final repository = _FakeRepository();
    final values = <ConnectionLoss>[];
    final sub = WatchConnectionLossUseCase(
      repository,
    ).execute().listen(values.add);

    repository.network.add(true);
    repository.server.add(true);
    await pumpEventQueue();
    repository.server.add(false);
    await pumpEventQueue();
    repository.network.add(false);
    await pumpEventQueue();
    repository.network.add(true);
    await pumpEventQueue();
    repository.server.add(true);
    repository.server.add(true);
    await pumpEventQueue();
    await sub.cancel();

    expect(values, [
      ConnectionLoss.none,
      ConnectionLoss.server,
      ConnectionLoss.network,
      ConnectionLoss.server,
      ConnectionLoss.none,
    ]);
  });
}
