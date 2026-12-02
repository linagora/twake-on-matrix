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
      apply: () async {
        await echoNotificationCounts(notificationCount: 0, highlightCount: 0);
        if (wasMarkedUnread) await echoMarkedUnread(false);
      },
      send: () async {
        if (hasUnreadMessages) await markRoomAndAllThreadsRead();
        if (wasMarkedUnread) await sendMarkedUnread(false);
      },
      rollback: () async {
        if (notificationCount == 0 && highlightCount == 0) {
          await echoNotificationCounts(
            notificationCount: previousNotificationCount,
            highlightCount: previousHighlightCount,
          );
        }
        if (wasMarkedUnread && !markedUnread) {
          await echoMarkedUnread(true);
        }
      },
    );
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
