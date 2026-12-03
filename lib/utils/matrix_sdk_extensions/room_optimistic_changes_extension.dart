import 'package:matrix/matrix.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/room_local_echo_extension.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/threaded_read_receipt_extension.dart';
import 'package:twake_chat/utils/optimistic_action.dart';
import 'package:twake_chat/utils/thread_unread/thread_unread_store.dart';

/// The chat list actions, each undone when the server refuses it.
extension RoomOptimisticChanges on Room {
  OptimisticChange readChange() {
    final wasMarkedUnread = markedUnread;
    final previousNotificationCount = notificationCount;
    final previousHighlightCount = highlightCount;
    final hasUnreadMessages = isUnreadWithThreads || hasNewMessagesWithThreads;
    return OptimisticChange(
      apply: () => _echoRead(wasMarkedUnread: wasMarkedUnread),
      send: () => _sendRead(
        hasUnreadMessages: hasUnreadMessages,
        wasMarkedUnread: wasMarkedUnread,
      ),
      rollback: () => _rollbackRead(
        notificationCount: previousNotificationCount,
        highlightCount: previousHighlightCount,
        wasMarkedUnread: wasMarkedUnread,
      ),
    );
  }

  Future<void> _echoRead({required bool wasMarkedUnread}) async {
    await echoNotificationCounts(notificationCount: 0, highlightCount: 0);
    if (wasMarkedUnread) await echoMarkedUnread(false);
  }

  Future<void> _sendRead({
    required bool hasUnreadMessages,
    required bool wasMarkedUnread,
  }) async {
    if (hasUnreadMessages) await markRoomAndAllThreadsRead();
    if (wasMarkedUnread) await sendMarkedUnread(false);
  }

  Future<void> _rollbackRead({
    required int notificationCount,
    required int highlightCount,
    required bool wasMarkedUnread,
  }) async {
    if (this.notificationCount == 0 && this.highlightCount == 0) {
      await echoNotificationCounts(
        notificationCount: notificationCount,
        highlightCount: highlightCount,
      );
    }
    if (wasMarkedUnread && !markedUnread) await echoMarkedUnread(true);
  }

  OptimisticChange unreadChange() => OptimisticChange(
    apply: () => echoMarkedUnread(true),
    send: () => sendMarkedUnread(true),
    rollback: () async {
      if (markedUnread) await echoMarkedUnread(false);
    },
  );

  OptimisticChange favouriteChange(bool favourite) => OptimisticChange(
    apply: () => echoFavourite(favourite),
    send: () => setFavourite(favourite),
    rollback: () async {
      if (isFavourite == favourite) {
        await echoFavourite(!favourite);
      }
    },
  );

  OptimisticChange pushRuleChange(PushRuleState state) {
    final from = pushRuleState;
    return OptimisticChange(
      apply: () => echoPushRuleState(state),
      send: () => sendPushRuleState(state, from: from),
      rollback: () async {
        if (pushRuleState == state) await echoPushRuleState(from);
      },
    );
  }
}
