import 'package:matrix/encryption.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/domain/poll/entities/poll_ref.dart';

class PollRelationsLoader {
  const PollRelationsLoader(this._client);

  final Client _client;

  Future<({List<Event> events, bool complete})> load(
    Room room,
    PollRef poll,
    String relType,
  ) async {
    final events = <Event>[];
    var complete = false;
    final seenCursors = <String>{};
    String? from;
    try {
      do {
        final page = await _client.getRelatingEventsWithRelType(
          poll.roomId,
          poll.pollEventId,
          relType,
          from: from,
        );
        events.addAll(page.chunk.map((e) => Event.fromMatrixEvent(e, room)));
        from = page.nextBatch;
      } while (from != null && seenCursors.add(from));
      complete = from == null;
    } on Exception catch (e, s) {
      Logs().w('PollRelationsLoader::load() $relType stopped early', e, s);
    }
    return (events: events, complete: complete);
  }

  Future<List<Event>> decrypt(Room room, List<Event> events) async {
    final encryption = _client.encryption;
    if (encryption == null || !_mayDecrypt(room)) return events;
    return [
      for (final event in events)
        event.type == EventTypes.Encrypted
            ? await _decryptOne(encryption, event)
            : event,
    ];
  }

  Future<Event> _decryptOne(Encryption encryption, Event event) async {
    try {
      return await encryption.decryptRoomEvent(event);
    } on Exception catch (e, s) {
      Logs().w('PollRelationsLoader::decrypt() kept encrypted', e, s);
      return event;
    }
  }

  bool _mayDecrypt(Room room) => room.encrypted && _client.encryptionEnabled;
}
