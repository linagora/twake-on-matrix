import 'package:matrix/matrix.dart';
import 'package:twake_chat/data/edit_history/datasources/edit_history_datasource.dart';
import 'package:twake_chat/domain/edit_history/entities/message_version.dart';
import 'package:twake_chat/domain/edit_history/exceptions/edit_history_exception.dart';

class EditHistoryDatasourceImpl implements EditHistoryDatasource {
  const EditHistoryDatasourceImpl(this._client);

  static const int pageSize = 50;

  final Client? _client;

  @override
  Future<List<MessageVersion>> getEdits(String roomId, String eventId) async {
    final client = _client;
    final room = client?.getRoomById(roomId);
    if (client == null || room == null) {
      throw EditHistoryRoomNotFoundException(roomId);
    }
    try {
      final response = await client.getRelatingEventsWithRelType(
        roomId,
        eventId,
        RelationshipTypes.edit,
        limit: pageSize,
        dir: Direction.b,
      );
      final versions = <MessageVersion>[];
      for (final matrixEvent in response.chunk) {
        final event = await _readable(
          client,
          Event.fromMatrixEvent(matrixEvent, room),
        );
        final version = _versionOf(event);
        if (version != null) versions.add(version);
      }
      return versions;
    } on Exception catch (e, s) {
      Logs().e('EditHistoryDatasourceImpl::getEdits() failed', e, s);
      throw EditHistoryLoadFailedException(roomId, eventId);
    }
  }

  Future<Event> _readable(Client client, Event event) async {
    final encryption = client.encryption;
    if (encryption == null || !_canDecrypt(client, event)) return event;
    return encryption.decryptRoomEvent(event);
  }

  bool _canDecrypt(Client client, Event event) =>
      event.type == EventTypes.Encrypted &&
      event.room.encrypted &&
      client.encryptionEnabled;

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
