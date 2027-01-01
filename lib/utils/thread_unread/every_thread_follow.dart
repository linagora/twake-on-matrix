import 'package:matrix/matrix.dart';
import 'package:twake_chat/config/app_config.dart';
import 'package:twake_chat/domain/room_notifications/entities/room_notification_prefs.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/thread/thread_relation_extension.dart';

/// The rooms with "Follow every thread". The option is read each time and
/// never saved as the choice of a thread: turned off, only the threads the
/// user chose or wrote in stay followed.
class EveryThreadFollow {
  EveryThreadFollow({
    required Client client,
    required RoomNotificationPrefs Function() prefs,
    required void Function(List<Event> replies) onStoredReplies,
  }) : _client = client,
       _prefs = prefs,
       _onStoredReplies = onStoredReplies;

  /// How far to look for the threads of a room, newest events first.
  static const _storedEventLimit = 300;

  final Client _client;
  final RoomNotificationPrefs Function() _prefs;
  final void Function(List<Event> replies) _onStoredReplies;

  /// The rooms whose stored replies were read since they have the option.
  final Set<String> _readRooms = {};

  /// Replaced by [clear].
  Object _session = Object();

  bool isOn(String roomId) =>
      AppConfig.threadsEnabled && _prefs().followsAllThreads(roomId);

  Iterable<String> get rooms =>
      AppConfig.threadsEnabled ? _prefs().roomsFollowingAllThreads : const [];

  /// Gives the replies stored on the device, oldest first: the threads which
  /// were there before the option, or before the app started. Once by room,
  /// the next replies are seen live.
  Future<void> readStoredReplies() {
    final on = rooms.toSet();
    _readRooms.removeWhere((roomId) => !on.contains(roomId));
    return Future.wait([
      for (final roomId in on.difference(_readRooms))
        if (_client.getRoomById(roomId) case final room?) _readRoom(room),
    ]);
  }

  /// Logout: what a read still running finds is dropped.
  void clear() {
    _session = Object();
    _readRooms.clear();
  }

  Future<void> _readRoom(Room room) async {
    final session = _session;
    _readRooms.add(room.id);
    try {
      final replies = await _storedRepliesOf(room);
      if (identical(session, _session)) _onStoredReplies(replies);
    } catch (e, s) {
      if (identical(session, _session)) _readRooms.remove(room.id);
      Logs().w('Unable to read the stored threads of a room', e, s);
    }
  }

  Future<List<Event>> _storedRepliesOf(Room room) async {
    final events = await _client.database.getEventList(
      room,
      limit: _storedEventLimit,
    );
    return [
      for (final event in events.reversed)
        if (event.status.isSynced && event.threadRootId != null) event,
    ];
  }
}
