import 'dart:async';

import 'package:matrix/matrix.dart';

final class _RoomLookup {
  bool resolved = false;
  bool cooling = false;
  int failures = 0;
  User? confirmed;
}

final class _LedgerState {
  final Map<String, _RoomLookup> rooms = {};
  bool sessionRejected = false;
  bool disposed = false;
  int pauses = 0;

  _RoomLookup of(Room room) => rooms.putIfAbsent(room.id, _RoomLookup.new);
}

final class SharedChatsLookupLedger {
  SharedChatsLookupLedger(this._maxAttempts, this._confirmedTtl);

  final int _maxAttempts;
  final Duration _confirmedTtl;
  final Set<Timer> _timers = {};
  final StreamController<void> _retryDue = StreamController<void>.broadcast();
  final _LedgerState _state = _LedgerState();

  Stream<void> get retryDue => _retryDue.stream;

  bool get sessionRejected => _state.sessionRejected;

  User? confirmed(Room room) => _state.rooms[room.id]?.confirmed;

  int failuresOf(Room room) => _state.rooms[room.id]?.failures ?? 0;

  bool shouldAsk(Room room) {
    final lookup = _state.rooms[room.id] ?? _RoomLookup();
    return !_state.disposed &&
        !_state.sessionRejected &&
        _state.pauses == 0 &&
        !lookup.resolved &&
        !lookup.cooling &&
        lookup.failures < _maxAttempts;
  }

  void resolve(Room room) =>
      _transition((state) => state.of(room).resolved = true);

  void confirm(Room room, User member) {
    _transition((state) {
      state.of(room)
        ..resolved = true
        ..confirmed = member;
    });
    _scheduleDue(_confirmedTtl, () {
      _transition((state) {
        state.of(room)
          ..resolved = false
          ..confirmed = null;
      });
    });
  }

  void fail(Room room, Duration retryIn) {
    _transition((state) => state.of(room).failures++);
    if (failuresOf(room) >= _maxAttempts) return;
    _transition((state) => state.of(room).cooling = true);
    _scheduleDue(retryIn, () {
      _transition((state) => state.of(room).cooling = false);
    });
  }

  void pause(Duration retryIn) {
    if (_state.disposed) return;
    _transition((state) => state.pauses++);
    _scheduleDue(retryIn, () => _transition((state) => state.pauses--));
  }

  void rejectSession() => _transition((state) => state.sessionRejected = true);

  void dispose() {
    _transition((state) => state.disposed = true);
    for (final timer in _timers) {
      timer.cancel();
    }
    _timers.clear();
    _retryDue.close();
  }

  void _scheduleDue(Duration delay, void Function() onDue) {
    if (_state.disposed) return;
    late final Timer timer;
    timer = Timer(delay, () {
      _timers.remove(timer);
      onDue();
      if (!_retryDue.isClosed) _retryDue.add(null);
    });
    _timers.add(timer);
  }

  void _transition(void Function(_LedgerState state) change) => change(_state);
}
