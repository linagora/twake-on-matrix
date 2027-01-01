import 'dart:async';

class ArchivedRoomsSessions {
  final Expando<ArchivedRoomsSession> _sessions = Expando();

  ArchivedRoomsSession of(Object account) =>
      _sessions[account] ??= ArchivedRoomsSession();
}

class ArchivedRoomsSession {
  Future<void> _last = Future.value();
  Completer<void> _retrying = Completer();
  final StreamController<void> _forgets = StreamController.broadcast();

  Stream<void> get forgets => _forgets.stream;

  void announceForget() => _forgets.add(null);

  final Set<String> _forgottenRoomIds = {};

  bool isForgotten(String roomId) => _forgottenRoomIds.contains(roomId);

  void markForgotten(String roomId) => _forgottenRoomIds.add(roomId);

  void clearForgotten(Iterable<String> roomIds) =>
      _forgottenRoomIds.removeAll(roomIds.toSet());

  /// A write of the queue failed and waits to run again.
  void announceRetry() {
    if (!_retrying.isCompleted) _retrying.complete();
  }

  void _endRetry() {
    if (_retrying.isCompleted) _retrying = Completer();
  }

  /// Ends with [write], or as soon as the queue is held by a retry: [write]
  /// then goes on in the background.
  Future<void> withoutRetries(Future<void> write) =>
      Future.any([write, _retrying.future]);

  Future<T> serialize<T>(Future<T> Function() task) {
    final run = _last.then((_) => task()).whenComplete(_endRetry);
    _last = run.then<void>((_) {}, onError: (_) {});
    return run;
  }
}
