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

  Event live(MatrixEvent event) => Event.fromMatrixEvent(event, room);

  static const _reference = {
    'rel_type': RelationshipTypes.reference,
    'event_id': pollId,
  };
}
