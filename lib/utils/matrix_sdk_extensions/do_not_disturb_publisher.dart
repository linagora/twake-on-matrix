import 'dart:async';

import 'package:matrix/matrix.dart' show Logs;
import 'package:twake_chat/domain/presence/sources/do_not_disturb_publish_source.dart';

class DoNotDisturbPublisher {
  DoNotDisturbPublisher(this._source);

  final DoNotDisturbPublishSource _source;
  StreamSubscription<void>? _changes;

  void start() {
    _changes = _source.watchDoNotDisturbRule().listen(
      (_) => unawaited(_publish()),
      onError: _onWatchError,
    );
  }

  Future<void> cancel() async {
    await _changes?.cancel();
  }

  Future<void> _publish() async {
    try {
      await _source.publishDoNotDisturb();
    } on Exception catch (e, s) {
      Logs().w('Failed to publish Do not disturb', e, s);
    }
  }

  void _onWatchError(Object error, StackTrace stackTrace) {
    if (error is! Exception) Error.throwWithStackTrace(error, stackTrace);
    Logs().w('Failed to watch the Do not disturb rule', error, stackTrace);
  }
}
