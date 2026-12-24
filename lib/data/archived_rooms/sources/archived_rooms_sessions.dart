import 'dart:async';

class ArchivedRoomsSessions {
  final Expando<ArchivedRoomsSession> _sessions = Expando();

  ArchivedRoomsSession of(Object account) =>
      _sessions[account] ??= ArchivedRoomsSession();
}

class ArchivedRoomsSession {
  Future<void> _last = Future.value();
  final StreamController<void> _forgets = StreamController.broadcast();

  Stream<void> get forgets => _forgets.stream;

  void announceForget() => _forgets.add(null);

  final Set<String> _forgottenRoomIds = {};

  bool isForgotten(String roomId) => _forgottenRoomIds.contains(roomId);

  Future<void> markForgotten(String roomId) =>
      serialize(() async => _forgottenRoomIds.add(roomId));

  Future<void> clearForgotten(Iterable<String> roomIds) {
    final cleared = roomIds.toSet();
    return serialize(() async => _forgottenRoomIds.removeAll(cleared));
  }

  Future<T> serialize<T>(Future<T> Function() task) {
    final run = _last.then((_) => task());
    _last = run.then<void>((_) {}, onError: (_) {});
    return run;
  }
}
