import 'package:matrix/matrix.dart';

class PollEventFixtures {
  const PollEventFixtures(this.room);

  static const roomId = '!room:example.com';
  static const pollId = r'$poll';
  static const alice = '@alice:example.com';
  static const bob = '@bob:example.com';

  final Room room;

  DateTime at(int minute) => DateTime.utc(2026, 12, 3, 10, minute);

  Event start({
    Map<String, Object?>? poll,
    String type = PollEventContent.startType,
  }) => Event(
    type: type,
    content: {
      PollEventContent.startType:
          poll ??
          {
            'question': {PollEventContent.mTextJsonKey: 'Lunch?'},
            'kind': 'org.matrix.msc3381.poll.disclosed',
            'max_selections': 1,
            'answers': [
              {'id': 'pizza', PollEventContent.mTextJsonKey: 'Pizza'},
              {'id': 'sushi', PollEventContent.mTextJsonKey: 'Sushi'},
            ],
          },
    },
    eventId: pollId,
    senderId: alice,
    originServerTs: at(0),
    room: room,
  );

  MatrixEvent response(
    String eventId,
    String senderId,
    List<String> answers,
    int minute,
  ) => MatrixEvent(
    type: PollEventContent.responseType,
    content: {
      'm.relates_to': _reference,
      PollEventContent.responseType: {'answers': answers},
    },
    eventId: eventId,
    senderId: senderId,
    originServerTs: at(minute),
  );

  MatrixEvent end(String eventId, String senderId, int minute) => MatrixEvent(
    type: PollEventContent.endType,
    content: {
      'm.relates_to': _reference,
      PollEventContent.endType: <String, Object?>{},
    },
    eventId: eventId,
    senderId: senderId,
    originServerTs: at(minute),
  );

  MatrixEvent edit(
    String eventId,
    String senderId,
    int minute, {
    String? question,
  }) => MatrixEvent(
    type: PollEventContent.startType,
    content: {
      'm.relates_to': {'rel_type': RelationshipTypes.edit, 'event_id': pollId},
      'm.new_content': {
        PollEventContent.startType: {
          'question': {
            PollEventContent.mTextJsonKey: question ?? 'Dinner at $minute?',
          },
          'answers': [
            {'id': 'ramen', PollEventContent.mTextJsonKey: 'Ramen'},
          ],
        },
      },
    },
    eventId: eventId,
    senderId: senderId,
    originServerTs: at(minute),
  );

  MatrixEvent encryptedVote(String eventId, String sessionId) => MatrixEvent(
    type: EventTypes.Encrypted,
    content: {
      'algorithm': 'm.megolm.v1.aes-sha2',
      'ciphertext': 'AwgA',
      'session_id': sessionId,
      'm.relates_to': _reference,
    },
    eventId: eventId,
    senderId: bob,
    originServerTs: at(1),
  );

  MatrixEvent redaction(String eventId, String redacts) => MatrixEvent(
    type: EventTypes.Redaction,
    content: {'redacts': redacts},
    eventId: eventId,
    senderId: bob,
    originServerTs: at(9),
  );

  MatrixEvent redacted(MatrixEvent event) => MatrixEvent.fromJson({
    ...event.toJson(),
    'unsigned': {
      'redacted_because': redaction(r'$redaction', event.eventId).toJson(),
    },
  });

  Event live(MatrixEvent event) => Event.fromMatrixEvent(event, room);

  static const _reference = {
    'rel_type': RelationshipTypes.reference,
    'event_id': pollId,
  };
}
