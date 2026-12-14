import 'dart:async';

import 'package:matrix/matrix.dart';
import 'package:twake_chat/domain/presence/usecases/publish_do_not_disturb_usecase.dart';

class DoNotDisturbPublisher {
  DoNotDisturbPublisher(this._client, this._publish);

  final Client _client;
  final PublishDoNotDisturbUseCase _publish;
  StreamSubscription<BasicEvent>? _changes;
  Future<void> _queue = Future.value();
  var _isCancelled = false;

  void start() {
    _changes = _client.onAccountData.stream
        .where((event) => event.type == 'm.push_rules')
        .listen((_) => _publishRule());
    _publishRule(waitForAccountData: true);
  }

  Future<void> cancel() async {
    _isCancelled = true;
    await _changes?.cancel();
  }

  void _publishRule({bool waitForAccountData = false}) {
    _queue = _queue
        .then((_) async {
          if (waitForAccountData) await _client.accountDataLoading;
          if (_isCancelled || !_client.isLogged()) return;
          await _publish.execute(isOn: _client.allPushNotificationsMuted);
        })
        .catchError((Object e, StackTrace s) {
          Logs().w('Failed to publish Do not disturb', e, s);
        });
  }
}
