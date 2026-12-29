import 'dart:async';

import 'package:matrix/matrix.dart';

class OwnDoNotDisturbRule {
  OwnDoNotDisturbRule._(this._client);

  factory OwnDoNotDisturbRule.of(Client client) =>
      _rules[client] ??= OwnDoNotDisturbRule._(client);

  static const _syncsUntilOneAskedAfterTheWrite = 2;
  static final _rules = Expando<OwnDoNotDisturbRule>();

  final Client _client;
  final _writtenChanges = StreamController<_WrittenRule?>.broadcast();
  _WrittenRule? _written;

  bool get isOn {
    final written = _written;
    return written != null && written.userId == _client.userID
        ? written.isOn
        : _client.allPushNotificationsMuted;
  }

  Stream<void> get writtenRuleChanges => _writtenChanges.stream;

  Stream<void> get writtenRuleEnds =>
      _writtenChanges.stream.where((written) => written == null);

  void keepUntilLaterSync(String? userId, {required bool isOn}) {
    final written = _WrittenRule(userId, isOn: isOn);
    _setWritten(written);
    _client.onSync.stream
        .where((sync) => sync.nextBatch.isNotEmpty)
        .take(_syncsUntilOneAskedAfterTheWrite)
        .listen(null, onDone: () => _drop(written));
  }

  void _drop(_WrittenRule written) {
    if (!identical(_written, written)) return;
    _setWritten(null);
  }

  void _setWritten(_WrittenRule? written) {
    _written = written;
    _writtenChanges.add(written);
  }
}

class _WrittenRule {
  _WrittenRule(this.userId, {required this.isOn});

  final String? userId;
  final bool isOn;
}
