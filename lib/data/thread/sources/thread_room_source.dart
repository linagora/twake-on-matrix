import 'package:matrix/matrix.dart';

const _rootLoadLimit = Duration(seconds: 10);

class ThreadRoomSource {
  const ThreadRoomSource(this._room, this._rootEventId);

  final Room _room;
  final String _rootEventId;

  Future<Event?> loadRoot() async {
    try {
      return await _room.getEventById(_rootEventId).timeout(_rootLoadLimit);
    } on Exception catch (e, s) {
      Logs().w('Unable to load the root of the thread', e, s);
      return null;
    }
  }

  Stream<Event> get redactions => _room.client.onTimelineEvent.stream.where(
    (e) => e.roomId == _room.id && e.type == EventTypes.Redaction,
  );

  Stream<String> get sessionKeys => _room.onSessionKeyReceived.stream;

  Future<Event?> decrypt(Event reply) async {
    final encryption = _room.client.encryption;
    if (encryption == null) return null;
    final decrypted = await encryption.decryptRoomEvent(reply);
    return decrypted.type == EventTypes.Encrypted ? null : decrypted;
  }
}
