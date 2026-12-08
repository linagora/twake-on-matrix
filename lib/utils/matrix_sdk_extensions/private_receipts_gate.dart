import 'dart:async';

import 'package:matrix/matrix.dart';
import 'package:twake_chat/data/private_receipts/models/private_receipts_content.dart';

class PrivateReceiptsGate {
  PrivateReceiptsGate(this._client) {
    _client.onSync.stream
        .where((update) => update.nextBatch.isNotEmpty)
        .listen(_onSynced);
  }

  static const _syncWait = Duration(seconds: 10);
  static const _content = PrivateReceiptsContent();

  final Client _client;
  final _askedBeforeStop = Expando<bool>();
  Completer<bool> _synced = Completer();
  Future<bool>? _deadline;
  int _stops = 0;
  bool _stopped = false;
  bool _turningOnInSync = false;
  int _turningOnHere = 0;

  bool get _isPrivate =>
      _turningOnHere > 0 ||
      _turningOnInSync ||
      _content.read(_client.accountData[PrivateReceiptsContent.type]?.content);

  Future<bool> allowsPublic() async {
    if (_isPrivate) return false;
    final synced = _synced.isCompleted
        ? _synced.future
        : _deadline ??= _synced.future.timeout(
            _syncWait,
            onTimeout: () => false,
          );
    return await synced && !_isPrivate;
  }

  void Function(SyncUpdate update) onSyncAsked() {
    final stops = _stops;
    return (update) {
      if (stops != _stops) _askedBeforeStop[update] = true;
      final turnsOn =
          update.accountData?.any(
            (data) =>
                data.type == PrivateReceiptsContent.type &&
                _content.read(data.content),
          ) ??
          false;
      if (turnsOn) _turningOnInSync = true;
    };
  }

  Future<void> keepPrivateWhile(Future<void> Function() turnOn) async {
    _turningOnHere++;
    try {
      await turnOn();
    } finally {
      _turningOnHere--;
    }
  }

  void onBackgroundSync({required bool enabled}) {
    _stopped = !enabled;
    if (enabled) return;
    _stops++;
    _deadline = null;
    if (_synced.isCompleted) _rearm();
  }

  void reset() {
    if (!_synced.isCompleted) _synced.complete(false);
    _stopped = false;
    _stops++;
    _rearm();
  }

  void _rearm() {
    _synced = Completer();
    _deadline = null;
  }

  void _onSynced(SyncUpdate update) {
    _turningOnInSync = false;
    if (_askedBeforeStop[update] ?? false) return;
    if (!_synced.isCompleted) _synced.complete(true);
    if (_stopped) _rearm();
  }
}
