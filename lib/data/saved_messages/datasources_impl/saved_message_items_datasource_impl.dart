import 'package:matrix/matrix.dart';
import 'package:twake_chat/data/saved_messages/datasources/saved_message_items_datasource.dart';
import 'package:twake_chat/domain/model/activity/activity_item.dart';
import 'package:twake_chat/domain/saved_messages/entities/saved_message_ref.dart';
import 'package:twake_chat/utils/activity/activity_event_extension.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/thread/thread_rules.dart';

class SavedMessageItemsDatasourceImpl implements SavedMessageItemsDatasource {
  const SavedMessageItemsDatasourceImpl(this._client);

  final Client? _client;

  @override
  Future<ActivityItem> activityItemOf(SavedMessageRef ref) async {
    final client = _client;
    final room = client?.getRoomById(ref.roomId);
    if (client == null || room == null) return _notLoaded(ref, roomName: '');
    final event = await _eventOf(client, room, ref.eventId);
    if (event == null) {
      return _notLoaded(ref, roomName: room.getLocalizedDisplayname());
    }
    final author = event.senderFromMemoryOrFallback;
    return ActivityItem(
      kind: ActivityKind.saved,
      roomId: room.id,
      roomName: room.getLocalizedDisplayname(),
      time: ref.savedAt,
      authorName: author.calcDisplayname(),
      authorAvatarUrl: author.avatarUrl,
      quote: event.activityText,
      eventId: event.eventId,
      threadRootId: ThreadRules.threadRootOf(event),
    );
  }

  Future<Event?> _eventOf(Client client, Room room, String eventId) async {
    try {
      final event = await room.getEventById(eventId);
      return await event?.decryptedBy(client);
    } on Exception catch (exception, stackTrace) {
      Logs().w(
        'SavedMessageItemsDatasourceImpl: saved message unavailable',
        exception,
        stackTrace,
      );
      return null;
    }
  }

  ActivityItem _notLoaded(SavedMessageRef ref, {required String roomName}) =>
      ActivityItem(
        kind: ActivityKind.saved,
        roomId: ref.roomId,
        roomName: roomName,
        time: ref.savedAt,
        authorName: '',
        eventId: ref.eventId,
        isInLoadedHistory: false,
      );
}
