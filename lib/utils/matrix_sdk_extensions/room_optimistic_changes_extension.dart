import 'package:matrix/matrix.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/room_local_echo_extension.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/threaded_read_receipt_extension.dart';
import 'package:twake_chat/utils/optimistic_action.dart';
import 'package:twake_chat/utils/thread_unread/thread_unread_store.dart';

typedef _ReadSnapshot = ({
  bool markedUnread,
  int notificationCount,
  int highlightCount,
  bool hasUnreadMessages,
});

/// The chat list actions, each undone when the server refuses it. Every
/// apply takes a fresh snapshot, so a Retry rolls back to the latest state.
extension RoomOptimisticChanges on Room {
  OptimisticChange readChange() {
    late _ReadSnapshot before;
    var receiptSent = false;
    return OptimisticChange(
      apply: () {
        before = _readSnapshot();
        receiptSent = false;
        return _echoRead(before);
      },
      send: () async {
        if (before.hasUnreadMessages) {
          receiptSent = await markRoomAndAllThreadsRead();
        }
        if (before.markedUnread) await sendMarkedUnread(false);
      },
      rollback: () => _rollbackRead(before, receiptSent: receiptSent),
    );
  }

  _ReadSnapshot _readSnapshot() => (
    markedUnread: markedUnread,
    notificationCount: notificationCount,
    highlightCount: highlightCount,
    hasUnreadMessages: isUnreadWithThreads || hasNewMessagesWithThreads,
  );

  Future<void> _echoRead(_ReadSnapshot before) async {
    await echoNotificationCounts(notificationCount: 0, highlightCount: 0);
    if (before.markedUnread) await echoMarkedUnread(false);
  }

  Future<void> _rollbackRead(
    _ReadSnapshot before, {
    required bool receiptSent,
  }) async {
    if (!receiptSent && _countsCleared) {
      await echoNotificationCounts(
        notificationCount: before.notificationCount,
        highlightCount: before.highlightCount,
      );
    }
    if (before.markedUnread && !markedUnread) await echoMarkedUnread(true);
  }

  bool get _countsCleared => notificationCount == 0 && highlightCount == 0;

  OptimisticChange unreadChange() {
    var wasMarkedUnread = false;
    return OptimisticChange(
      apply: () {
        wasMarkedUnread = markedUnread;
        return echoMarkedUnread(true);
      },
      send: () => sendMarkedUnread(true),
      rollback: () async {
        if (!wasMarkedUnread && markedUnread) await echoMarkedUnread(false);
      },
    );
  }

  OptimisticChange favouriteChange(bool favourite) {
    var wasFavourite = !favourite;
    return OptimisticChange(
      apply: () {
        wasFavourite = isFavourite;
        return echoFavourite(favourite);
      },
      send: () => setFavourite(favourite),
      rollback: () async {
        if (isFavourite == favourite && wasFavourite != favourite) {
          await echoFavourite(wasFavourite);
        }
      },
    );
  }

  OptimisticChange pushRuleChange(PushRuleState state) {
    late PushRuleState from;
    return OptimisticChange(
      apply: () {
        from = pushRuleState;
        return echoPushRuleState(state);
      },
      send: () => sendPushRuleState(state, from: from),
      rollback: () async {
        if (pushRuleState == state) await echoPushRuleState(from);
      },
    );
  }
}
