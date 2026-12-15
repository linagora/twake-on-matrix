import 'dart:async';

import 'package:matrix/matrix.dart';
import 'package:twake_chat/data/presence/datasources/own_presence_datasource.dart';

class DoNotDisturbPublisher {
  DoNotDisturbPublisher(this._client, this._ownPresence);

  final Client _client;
  final OwnPresenceDatasource _ownPresence;
  StreamSubscription<BasicEvent>? _changes;
  var _isCancelled = false;

  void start() {
    _changes = _client.onAccountData.stream
        .where((event) => event.type == EventTypes.PushRules)
        .listen((_) => unawaited(_publish()));
    unawaited(_publish(afterAccountData: true));
  }

  Future<void> cancel() async {
    _isCancelled = true;
    await _changes?.cancel();
  }

  Future<void> _publish({bool afterAccountData = false}) async {
    try {
      if (afterAccountData) await _client.accountDataLoading;
      if (_isCancelled || !_client.isLogged()) return;
      await _ownPresence.publishDoNotDisturb();
    } on Exception catch (e, s) {
      Logs().w('Failed to publish Do not disturb', e, s);
    }
  }
}
