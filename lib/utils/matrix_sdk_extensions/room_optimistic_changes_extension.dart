import 'package:matrix/matrix.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/room_local_echo_extension.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/threaded_read_receipt_extension.dart';
import 'package:twake_chat/utils/optimistic_action.dart';
import 'package:twake_chat/utils/thread_unread/thread_unread_store.dart';

typedef _Counts = ({int notificationCount, int highlightCount});

const _Counts _noCounts = (notificationCount: 0, highlightCount: 0);

/// The last value the server confirmed for one action on one room, kept while
/// changes to it are in flight, so a refused change never rolls back to the
/// echo of another one still waiting for its answer.
class _Confirmed<T> {
  static final _byRoom = Expando<Map<String, _Confirmed<Object?>>>();

  final Room _room;
  final String _key;
  T value;
  int _inFlight = 0;

  _Confirmed._(this._room, this._key, this.value);

  static _Confirmed<T> start<T>(Room room, String key, T current) {
    final byKey = _byRoom[room] ??= {};
    final confirmed =
        (byKey[key] ??= _Confirmed<T>._(room, key, current)) as _Confirmed<T>;
    confirmed._inFlight++;
    return confirmed;
  }

  /// Ends one change, and tells whether no other one is still in flight.
  bool settle() {
    if (--_inFlight > 0) return false;
    _byRoom[_room]?.remove(_key);
    return true;
  }
}

/// The chat list actions, each undone when the server refuses it. Every
/// apply takes a fresh snapshot, so a Retry rolls back to the latest state.
extension RoomOptimisticChanges on Room {
  OptimisticChange readChange() {
    late _Confirmed<bool> unread;
    late _Confirmed<_Counts> counts;
    late bool wasMarkedUnread;
    late bool hadUnreadMessages;
    return OptimisticChange(
      apply: () async {
        wasMarkedUnread = markedUnread;
        hadUnreadMessages = isUnreadWithThreads || hasNewMessagesWithThreads;
        unread = _Confirmed.start(this, 'markedUnread', markedUnread);
        counts = _Confirmed.start(this, 'counts', _counts);
        await echoNotificationCounts(notificationCount: 0, highlightCount: 0);
        if (wasMarkedUnread) await echoMarkedUnread(false);
      },
      send: () async {
        if (hadUnreadMessages && await markRoomAndAllThreadsRead()) {
          counts.value = _noCounts;
        }
        if (wasMarkedUnread) {
          await sendMarkedUnread(false);
          unread.value = false;
        }
        counts.settle();
        unread.settle();
      },
      rollback: () async {
        final countsSettled = counts.settle();
        final unreadSettled = unread.settle();
        if (countsSettled && _counts == _noCounts) {
          await _echoCounts(counts.value);
        }
        if (unreadSettled && !markedUnread && unread.value) {
          await echoMarkedUnread(true);
        }
      },
    );
  }

  _Counts get _counts =>
      (notificationCount: notificationCount, highlightCount: highlightCount);

  Future<void> _echoCounts(_Counts counts) async {
    if (counts == _noCounts) return;
    await echoNotificationCounts(
      notificationCount: counts.notificationCount,
      highlightCount: counts.highlightCount,
    );
  }

  OptimisticChange unreadChange() {
    late _Confirmed<bool> unread;
    return OptimisticChange(
      apply: () {
        unread = _Confirmed.start(this, 'markedUnread', markedUnread);
        return echoMarkedUnread(true);
      },
      send: () async {
        await sendMarkedUnread(true);
        unread
          ..value = true
          ..settle();
      },
      rollback: () async {
        if (unread.settle() && markedUnread && !unread.value) {
          await echoMarkedUnread(false);
        }
      },
    );
  }

  OptimisticChange favouriteChange(bool favourite) {
    late _Confirmed<bool> confirmed;
    return OptimisticChange(
      apply: () {
        confirmed = _Confirmed.start(this, 'favourite', isFavourite);
        return echoFavourite(favourite);
      },
      send: () async {
        await setFavourite(favourite);
        confirmed
          ..value = favourite
          ..settle();
      },
      rollback: () async {
        if (confirmed.settle() &&
            isFavourite == favourite &&
            confirmed.value != favourite) {
          await echoFavourite(confirmed.value);
        }
      },
    );
  }

  OptimisticChange pushRuleChange(PushRuleState state) {
    late PushRuleState from;
    late _Confirmed<PushRuleState> confirmed;
    return OptimisticChange(
      apply: () {
        from = pushRuleState;
        confirmed = _Confirmed.start(this, 'pushRule', from);
        return echoPushRuleState(state);
      },
      send: () async {
        await sendPushRuleState(state, from: from);
        confirmed
          ..value = state
          ..settle();
      },
      rollback: () async {
        if (confirmed.settle() &&
            pushRuleState == state &&
            confirmed.value != state) {
          await echoPushRuleState(confirmed.value);
        }
      },
    );
  }
}
