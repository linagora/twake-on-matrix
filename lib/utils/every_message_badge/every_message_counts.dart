import 'package:flutter/foundation.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/domain/model/thread/thread_unread.dart';
import 'package:twake_chat/domain/room_notifications/entities/room_notification_prefs.dart';
import 'package:twake_chat/utils/every_message_badge/push_off_rooms.dart';
import 'package:twake_chat/utils/every_message_badge/stored_unread_tally.dart';

/// The unread messages which the server does not count. `notification_count`
/// only holds the events a push rule notifies: none at Nothing, the mentions
/// at Mentions only, none at all with the pushes of the room off. The rooms
/// with "Badge every new message" or with their pushes off are counted from
/// the events stored on the device, as the web counts the events it holds:
/// after a gap in the sync, the older ones are not counted.
class EveryMessageCounts {
  EveryMessageCounts({
    required Client client,
    required void Function(String roomId) onChanged,
  }) : _client = client,
       _onChanged = onChanged;

  static const _pageSize = 50;

  /// Once the main timeline is read, how far to look for unread replies.
  static const _threadSearchLimit = 300;

  static const _countingAccountData = {
    roomNotificationPrefsAccountDataType,
    EventTypes.PushRules,
    'm.ignored_user_list',
  };

  final Client _client;
  final void Function(String roomId) _onChanged;

  late final PushOffRooms _pushOffRooms = PushOffRooms(_client);

  /// By room, then by timeline, as [StoredUnreadTally.unread].
  final Map<String, Map<String, StoredUnread>> _counts = {};

  /// The counts running, by room: true when to run again.
  final Map<String, bool> _running = {};

  /// Replaced by [clear].
  Object _session = Object();

  Map<String, Object?>? _prefsContent;
  RoomNotificationPrefs _prefs = const RoomNotificationPrefs.empty();

  /// The options of every room, as last synced. Parsed again only when the
  /// content was replaced.
  RoomNotificationPrefs get prefs {
    final content =
        _client.accountData[roomNotificationPrefsAccountDataType]?.content;
    if (!identical(content, _prefsContent)) {
      _prefsContent = content;
      _prefs = RoomNotificationPrefs.fromAccountData(content);
    }
    return _prefs;
  }

  Iterable<String> get countedRooms => _counts.keys;

  bool isOn(Room room) => prefs.badgesEveryMessage(room.id);

  int mainCountOf(Room room) => _mainOf(room).messages;

  ThreadCounts mainNotifiedOf(Room room) => _mainOf(room).notified;

  StoredUnread _mainOf(Room room) =>
      _counts[room.id]?[StoredUnreadTally.mainTimeline] ??
      StoredUnreadTally.none;

  /// The unread replies by thread, followed or not.
  Map<String, int> threadCountsOf(String roomId) => {
    for (final MapEntry(key: rootId, value: unread) in _threadsOf(roomId))
      if (unread.messages > 0) rootId: unread.messages,
  };

  Map<String, ThreadCounts> threadsNotifiedOf(String roomId) => {
    for (final MapEntry(key: rootId, value: unread) in _threadsOf(roomId))
      if (unread.notified.notificationCount > 0) rootId: unread.notified,
  };

  Iterable<String> threadIdsOf(String roomId) =>
      _threadsOf(roomId).map((thread) => thread.key);

  Iterable<MapEntry<String, StoredUnread>> _threadsOf(String roomId) =>
      (_counts[roomId]?.entries ?? const []).where(
        (timeline) => timeline.key != StoredUnreadTally.mainTimeline,
      );

  /// Counts again the rooms a sync may have changed.
  Future<void> applySync(SyncUpdate update) {
    final changesAll =
        update.accountData?.any(
          (data) => _countingAccountData.contains(data.type),
        ) ??
        false;
    if (changesAll) return refreshAll();
    final touched = {
      ...?update.rooms?.join?.keys,
      ...?update.rooms?.leave?.keys,
    };
    return _refreshEach(_rooms.where(touched.contains));
  }

  Future<void> refreshAll() => _refreshEach(_rooms);

  Future<void> _refreshEach(Iterable<String> roomIds) async {
    for (final roomId in roomIds.toList()) {
      await _refresh(roomId);
    }
  }

  /// The rooms to count, and those which were until now.
  Set<String> get _rooms => {
    ...prefs.roomsBadgingEveryMessage,
    ..._pushOffRooms.ids,
    ..._counts.keys,
  };

  /// Logout: what a count still running finds is dropped.
  void clear() {
    _session = Object();
    _counts.clear();
  }

  /// One count at a time by room; a change meanwhile runs it again.
  Future<void> _refresh(String roomId) async {
    if (_running.containsKey(roomId)) {
      _running[roomId] = true;
      return;
    }
    try {
      do {
        _running[roomId] = false;
        final session = _session;
        final counts = await _countOf(roomId);
        if (identical(session, _session)) _store(roomId, counts);
      } while (_running[roomId] ?? false);
    } catch (e, s) {
      Logs().w('Unable to count the unread messages of a room', e, s);
    } finally {
      _running.remove(roomId);
    }
  }

  void _store(String roomId, Map<String, StoredUnread> counts) {
    if (mapEquals(_counts[roomId] ?? const {}, counts)) return;
    if (counts.isEmpty) {
      _counts.remove(roomId);
    } else {
      _counts[roomId] = counts;
    }
    _onChanged(roomId);
  }

  Future<Map<String, StoredUnread>> _countOf(String roomId) async {
    final room = _client.getRoomById(roomId);
    if (room == null || room.membership != Membership.join) return const {};
    final pushRules = _pushOffRooms.otherRulesOf(room);
    final countsEveryMessage =
        isOn(room) &&
        (pushRules != null || room.pushRuleState != PushRuleState.notify);
    if (pushRules == null && !countsEveryMessage) return const {};
    if (pushRules != null) await _loadOwnMember(room);
    late StoredUnreadTally tally;
    // `onSync` fires before the events of the sync are written: a transaction
    // waits for them.
    await _client.database.transaction(() async {
      tally = StoredUnreadTally(
        room,
        countsEveryMessage: countsEveryMessage,
        pushRules: pushRules,
      );
      await _readInto(tally, room);
    });
    return tally.unread;
  }

  Future<void> _loadOwnMember(Room room) async {
    final userId = _client.userID;
    if (userId == null) return;
    if (room.getState(EventTypes.RoomMember, userId) != null) return;
    final member = await _client.database.getUser(userId, room);
    if (member != null) room.setState(member);
  }

  Future<void> _readInto(StoredUnreadTally tally, Room room) async {
    for (var start = 0; !_isOver(tally, start); start += _pageSize) {
      final page = await _client.database.getEventList(
        room,
        start: start,
        limit: _pageSize,
      );
      if (page.isEmpty) return;
      page.forEach(tally.add);
    }
  }

  static bool _isOver(StoredUnreadTally tally, int read) =>
      tally.isRoomRead ||
      (tally.isMainTimelineRead && read >= _threadSearchLimit);
}
