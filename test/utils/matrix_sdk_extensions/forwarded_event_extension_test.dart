import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/forwarded_event_extension.dart';

import '../../fake_client.dart';

void main() {
  final room = Room(
    id: '!r:x',
    client: Client('forwarded-test', database: MockDatabase()),
  );

  Event event(Map<String, Object?> content, {Map<String, Object?>? unsigned}) =>
      Event(
        content: content,
        type: EventTypes.Message,
        eventId: r'$e',
        senderId: '@a:x',
        originServerTs: DateTime(2026, 12, 8),
        unsigned: unsigned,
        room: room,
      );

  const forwarded = {
    'msgtype': 'm.text',
    'body': 'hello',
    'app.twake.chat.forwarded': <String, Object?>{},
  };

  test('a message carrying the mark is forwarded', () {
    expect(event(forwarded).isForwarded, isTrue);
  });

  test('a deleted message is no longer forwarded', () {
    final deleted = event(
      forwarded,
      unsigned: {
        'redacted_because': {
          'type': EventTypes.Redaction,
          'content': <String, Object?>{},
          'event_id': r'$r',
          'sender': '@a:x',
          'origin_server_ts': 0,
        },
      },
    );

    expect(deleted.isForwarded, isFalse);
  });

  test('an edit cannot turn a message into a forward', () {
    final edited = event({
      'msgtype': 'm.text',
      'body': 'hello',
      'm.new_content': forwarded,
    });

    expect(edited.isForwarded, isFalse);
  });
}
