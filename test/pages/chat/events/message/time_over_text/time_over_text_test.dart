import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/pages/chat/events/message/message_content_with_timestamp_builder.dart';

import '../../../../../lenient_database.dart';

void main() {
  late Room room;

  setUpAll(() async {
    room = await getLenientRoom('!group:example.com');
  });

  Event eventOf(String type, Map<String, Object?> content) => Event(
    content: content,
    type: type,
    eventId: r'$event',
    senderId: room.client.userID!,
    originServerTs: DateTime.utc(2026, 12, 4, 10),
    room: room,
  );

  test('a text message shows its time over the text', () {
    final text = eventOf(EventTypes.Message, {
      'body': 'Hello',
      'msgtype': MessageTypes.Text,
    });

    expect(MessageContentWithTimestampBuilder.showsTimeOverText(text), isTrue);
  });

  test('a poll shows its time only in its own footer', () {
    final poll = eventOf(PollEventContent.startType, {
      'body': 'Lunch?\n1. Pizza\n2. Sushi',
      PollEventContent.startType: {
        'question': {PollEventContent.mTextJsonKey: 'Lunch?'},
        'answers': [
          {'id': 'pizza', PollEventContent.mTextJsonKey: 'Pizza'},
          {'id': 'sushi', PollEventContent.mTextJsonKey: 'Sushi'},
        ],
      },
    });

    expect(MessageContentWithTimestampBuilder.showsTimeOverText(poll), isFalse);
  });

  test('a file shows its time in its own footer', () {
    final file = eventOf(EventTypes.Message, {
      'body': 'notes.pdf',
      'msgtype': MessageTypes.File,
    });

    expect(MessageContentWithTimestampBuilder.showsTimeOverText(file), isFalse);
  });
}
