import 'package:matrix/matrix.dart';
import 'package:twake_chat/domain/matrix_events/poll_event_types.dart';
import 'package:twake_chat/domain/model/thread/thread_unread.dart';
import 'package:twake_chat/utils/every_message_badge/room_push_rules.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/thread/thread_rules.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/threaded_read_receipt_extension.dart';

typedef StoredUnread = ({int messages, ThreadCounts notified});

/// Counts the unread messages of a room from its stored events, given newest
/// first, as the web does from the events it holds (`readMainState.ts` and
/// `readThreadStates.ts`): what comes after the read receipt and the last
/// message of the user, by timeline. A receipt on an event which is not stored
/// is older than all of them: they are all unread.
class StoredUnreadTally {
  StoredUnreadTally(
    Room room, {
    required bool countsEveryMessage,
    required RoomPushRules? pushRules,
  }) : _countsEveryMessage = countsEveryMessage,
       _pushRules = pushRules,
       _ownUserId = room.client.userID,
       _ignoredUserIds = room.client.ignoredUsers.toSet(),
       _roomReceipts = _idsOf(room.receiptState.global) {
    _addReceipts(mainTimeline, room.receiptState.mainThread);
    room.receiptState.byThread.forEach(_addReceipts);
  }

  static const mainTimeline = ThreadedReadReceiptExtension.mainThreadId;

  static const _messageTypes = {
    EventTypes.Message,
    EventTypes.Encrypted,
    ...PollEventTypes.starts,
  };

  static const _hiddenRelations = {
    RelationshipTypes.edit,
    RelationshipTypes.reference,
  };

  static const StoredUnread none = (
    messages: 0,
    notified: (notificationCount: 0, highlightCount: 0),
  );

  final bool _countsEveryMessage;
  final RoomPushRules? _pushRules;
  final String? _ownUserId;
  final Set<String> _ignoredUserIds;

  /// The unthreaded receipts: they read every timeline (MSC3771).
  final Set<String> _roomReceipts;

  /// The timelines read up to an event, by the id of this event.
  final Map<String, Set<String>> _timelineReceipts = {};
  final Set<String> _readTimelines = {};
  bool _isRoomRead = false;

  /// By timeline: [mainTimeline] or the root of a thread.
  final Map<String, StoredUnread> unread = {};

  /// Nothing older can be unread.
  bool get isRoomRead => _isRoomRead;

  /// Nothing older can be unread, but for the replies of a thread.
  bool get isMainTimelineRead =>
      _isRoomRead || _readTimelines.contains(mainTimeline);

  void _addReceipts(String timeline, LatestReceiptStateForTimeline? receipts) {
    for (final eventId in _idsOf(receipts)) {
      (_timelineReceipts[eventId] ??= {}).add(timeline);
    }
  }

  static Set<String> _idsOf(LatestReceiptStateForTimeline? receipts) => {
    ?receipts?.latestOwnReceipt?.eventId,
    ?receipts?.ownPublic?.eventId,
    ?receipts?.ownPrivate?.eventId,
  };

  void add(Event event) {
    if (_isRoomRead || !event.status.isSynced) return;
    _isRoomRead = _roomReceipts.contains(event.eventId);
    _readTimelines.addAll(_timelineReceipts[event.eventId] ?? const {});
    if (_isRoomRead || _isHidden(event)) return;
    final timeline = ThreadRules.threadRootOf(event) ?? mainTimeline;
    if (event.senderId == _ownUserId) {
      if (_isMessage(event)) _readTimelines.add(timeline);
      return;
    }
    if (_readTimelines.contains(timeline)) return;
    if (_ignoredUserIds.contains(event.senderId)) return;
    final counts = _countsOf(event);
    if (counts == none) return;
    unread.update(timeline, (it) => it.plus(counts), ifAbsent: () => counts);
  }

  StoredUnread _countsOf(Event event) => (
    messages: _countsEveryMessage && _isMessage(event) ? 1 : 0,
    notified: _pushRules?.countsOf(event) ?? none.notified,
  );

  static bool _isMessage(Event event) => _messageTypes.contains(event.type);

  static bool _isHidden(Event event) =>
      event.redacted || _hiddenRelations.contains(event.relationshipType);
}

extension on StoredUnread {
  StoredUnread plus(StoredUnread other) => (
    messages: messages + other.messages,
    notified: (
      notificationCount:
          notified.notificationCount + other.notified.notificationCount,
      highlightCount: notified.highlightCount + other.notified.highlightCount,
    ),
  );
}
