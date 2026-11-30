import 'package:matrix/matrix.dart';
import 'package:twake_chat/data/edit_history/datasources/edit_history_datasource.dart';
import 'package:twake_chat/domain/edit_history/entities/message_version.dart';
import 'package:twake_chat/domain/edit_history/exceptions/edit_history_exception.dart';

class EditHistoryDatasourceImpl implements EditHistoryDatasource {
  const EditHistoryDatasourceImpl(this._client);

  static const int pageSize = 50;

  final Client _client;

  @override
  Future<List<MessageVersion>> getEdits(String roomId, String eventId) async {
    final room = _client.getRoomById(roomId);
    if (room == null) throw EditHistoryRoomNotFoundException(roomId);
    try {
      final response = await _client.getRelatingEventsWithRelType(
        roomId,
        eventId,
        RelationshipTypes.edit,
        limit: pageSize,
        dir: Direction.b,
      );
      final versions = <MessageVersion>[];
      for (final matrixEvent in response.chunk) {
        final event = await _readable(Event.fromMatrixEvent(matrixEvent, room));
        final version = _versionOf(event);
        if (version != null) versions.add(version);
      }
      return versions;
    } on Exception catch (e, s) {
      Logs().e('EditHistoryDatasourceImpl::getEdits() failed', e, s);
      throw EditHistoryLoadFailedException(roomId, eventId);
    }
  }

  Future<Event> _readable(Event event) async {
    final encryption = _client.encryption;
    if (event.type != EventTypes.Encrypted ||
        !event.room.encrypted ||
        !_client.encryptionEnabled ||
        encryption == null) {
      return event;
    }
    return encryption.decryptRoomEvent(event);
  }

  MessageVersion? _versionOf(Event event) {
    final body = event.content
        .tryGetMap<String, Object?>('m.new_content')
        ?.tryGet<String>('body');
    if (body == null) return null;
    return MessageVersion(
      body: body,
      sentAt: event.originServerTs,
      senderId: event.senderId,
    );
  }
}
