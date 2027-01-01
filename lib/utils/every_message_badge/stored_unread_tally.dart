import 'package:matrix/matrix.dart';
import 'package:twake_chat/domain/matrix_events/poll_event_types.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/thread/thread_rules.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/threaded_read_receipt_extension.dart';

/// Counts the unread messages of a room from its stored events, given newest
/// first, as the web does from the events it holds (`readMainState.ts` and
/// `readThreadStates.ts`): what comes after the read receipt and the last
/// message of the user, by timeline. A receipt on an event which is not stored
/// is older than all of them: they are all unread.
class StoredUnreadTally {
  StoredUnreadTally(Room room)
    : _ownUserId = room.client.userID,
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

  final String? _ownUserId;
  final Set<String> _ignoredUserIds;

  /// The unthreaded receipts: they read every timeline (MSC3771).
  final Set<String> _roomReceipts;

  /// The timelines read up to an event, by the id of this event.
  final Map<String, Set<String>> _timelineReceipts = {};
  final Set<String> _readTimelines = {};
  bool _isRoomRead = false;

  /// The unread messages by timeline: [mainTimeline] or the root of a thread.
  final Map<String, int> unread = {};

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
    if (_isRoomRead || !_isMessage(event)) return;
    final timeline = ThreadRules.threadRootOf(event) ?? mainTimeline;
    if (event.senderId == _ownUserId) _readTimelines.add(timeline);
    if (_readTimelines.contains(timeline)) return;
    if (_ignoredUserIds.contains(event.senderId)) return;
    unread.update(timeline, (count) => count + 1, ifAbsent: () => 1);
  }

  static bool _isMessage(Event event) =>
      _messageTypes.contains(event.type) &&
      !event.redacted &&
      !_hiddenRelations.contains(event.relationshipType);
}
