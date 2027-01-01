import 'package:flutter/foundation.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/domain/room_notifications/entities/room_notification_prefs.dart';
import 'package:twake_chat/utils/every_message_badge/stored_unread_tally.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/push_off_rule_extension.dart';

/// The unread messages of the rooms with "Badge every new message" which the
/// server does not count. `notification_count` only holds the events a push
/// rule notifies: none at Nothing, the mentions at Mentions only. These rooms
/// are counted from the events stored on the device, as the web counts the
/// events it holds: after a gap in the sync, the older ones are not counted.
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

  /// By room, then by timeline, as [StoredUnreadTally.unread].
  final Map<String, Map<String, int>> _counts = {};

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

  int mainCountOf(Room room) =>
      _counts[room.id]?[StoredUnreadTally.mainTimeline] ?? 0;

  /// The unread replies by thread, followed or not.
  Map<String, int> threadCountsOf(String roomId) =>
      {...?_counts[roomId]}..remove(StoredUnreadTally.mainTimeline);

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
    return Future.wait(_rooms.where(touched.contains).map(_refresh));
  }

  Future<void> refreshAll() => Future.wait(_rooms.map(_refresh));

  /// The rooms with the option, and those which just lost it.
  Set<String> get _rooms => {
    ...prefs.roomsBadgingEveryMessage,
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

  void _store(String roomId, Map<String, int> counts) {
    if (mapEquals(_counts[roomId] ?? const {}, counts)) return;
    if (counts.isEmpty) {
      _counts.remove(roomId);
    } else {
      _counts[roomId] = counts;
    }
    _onChanged(roomId);
  }

  Future<Map<String, int>> _countOf(String roomId) async {
    final room = _client.getRoomById(roomId);
    if (room == null || !_isToCount(room)) return const {};
    late StoredUnreadTally tally;
    // `onSync` fires before the events of the sync are written: a transaction
    // waits for them.
    await _client.database.transaction(() async {
      tally = StoredUnreadTally(room);
      await _readInto(tally, room);
    });
    return tally.unread;
  }

  /// At All messages the server counts, unless the pushes of the room are off.
  bool _isToCount(Room room) =>
      room.membership == Membership.join &&
      isOn(room) &&
      (room.pushRuleState != PushRuleState.notify ||
          _client.hasEnabledPushOffRule(room.id));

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
