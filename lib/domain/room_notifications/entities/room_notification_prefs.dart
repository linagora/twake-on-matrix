/// Account data shared with the web (`roomNotificationPrefs.ts`): the options
/// of the user about the notifications of each room.
const roomNotificationPrefsAccountDataType =
    'app.twake.chat.room_notification_prefs';

/// The options of `app.twake.chat.room_notification_prefs`:
/// `{ "rooms": { "<roomId>": { "badge_every_message": true,
/// "follow_all_threads": true } } }`.
class RoomNotificationPrefs {
  const RoomNotificationPrefs.empty() : _rooms = const {};

  const RoomNotificationPrefs._(this._rooms);

  /// Malformed entries are ignored, as on the web.
  factory RoomNotificationPrefs.fromAccountData(Map<String, Object?>? content) {
    final rooms = content?['rooms'];
    if (rooms is! Map) return const RoomNotificationPrefs.empty();
    return RoomNotificationPrefs._({
      for (final MapEntry(:key, :value) in rooms.entries)
        if (key is String && value is Map) key: value,
    });
  }

  static const _badgeEveryMessageKey = 'badge_every_message';
  static const _followAllThreadsKey = 'follow_all_threads';

  final Map<String, Map<Object?, Object?>> _rooms;

  /// "Badge every new message": the room counts all its unread messages,
  /// whatever its notification level.
  bool badgesEveryMessage(String roomId) =>
      _isOn(_rooms[roomId], _badgeEveryMessageKey);

  Iterable<String> get roomsBadgingEveryMessage =>
      _rooms.keys.where(badgesEveryMessage);

  /// "Follow every thread": every thread of the room is followed, unless the
  /// user chose otherwise for the thread.
  bool followsAllThreads(String roomId) =>
      _isOn(_rooms[roomId], _followAllThreadsKey);

  Iterable<String> get roomsFollowingAllThreads =>
      _rooms.keys.where(followsAllThreads);

  /// An option is `true` or absent.
  static bool _isOn(Map<Object?, Object?>? room, String key) =>
      room?[key] == true;
}
