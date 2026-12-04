import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/domain/translation/entities/translatable_message.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/translation/event_translation_extension.dart';

import '../../fake_client.dart';

void main() {
  late Room room;

  setUpAll(() async {
    room = Room(
      client: await getClient(),
      id: '!test:example.com',
      membership: Membership.join,
    );
  });

  Event eventWith(
    Map<String, dynamic> content, {
    String senderId = '@bob:example.com',
    Map<String, dynamic>? unsigned,
  }) => Event(
    senderId: senderId,
    type: EventTypes.Message,
    room: room,
    eventId: r'$event',
    content: content,
    originServerTs: DateTime.utc(2026, 11, 30),
    unsigned: unsigned,
  );

  test('a text of someone else maps to text', () {
    final message = eventWith({
      'msgtype': MessageTypes.Text,
      'body': 'Hola',
    }).translatableMessage;

    expect(message.eventId, r'$event');
    expect(message.kind, MessageTextKind.text);
    expect(message.isOwn, isFalse);
    expect(message.text, 'Hola');
  });

  test('an emote maps to emote', () {
    final message = eventWith({
      'msgtype': MessageTypes.Emote,
      'body': 'waves',
    }).translatableMessage;

    expect(message.kind, MessageTextKind.emote);
  });

  test('a notice maps to other', () {
    final message = eventWith({
      'msgtype': MessageTypes.Notice,
      'body': 'bot says',
    }).translatableMessage;

    expect(message.kind, MessageTextKind.other);
  });

  test('an image maps to other', () {
    final message = eventWith({
      'msgtype': MessageTypes.Image,
      'body': 'photo.png',
      'url': 'mxc://example.com/photo',
    }).translatableMessage;

    expect(message.kind, MessageTextKind.other);
  });

  test('m.bad.encrypted maps to other', () {
    final message = eventWith({
      'msgtype': MessageTypes.BadEncrypted,
      'body': 'cannot decrypt',
    }).translatableMessage;

    expect(message.kind, MessageTextKind.other);
  });

  test('a redacted message maps to other', () {
    final message = eventWith(
      {'msgtype': MessageTypes.Text, 'body': 'gone'},
      unsigned: {
        'redacted_because': {
          'type': EventTypes.Redaction,
          'event_id': r'$redaction',
          'sender': '@bob:example.com',
          'origin_server_ts': 1764460800000,
          'content': <String, dynamic>{},
        },
      },
    ).translatableMessage;

    expect(message.kind, MessageTextKind.other);
  });

  test('own message is own', () {
    final message = eventWith({
      'msgtype': MessageTypes.Text,
      'body': 'Hi',
    }, senderId: room.client.userID!).translatableMessage;

    expect(message.isOwn, isTrue);
  });

  test('a reply sends only its own text', () {
    final message = eventWith({
      'msgtype': MessageTypes.Text,
      'body': '> <@bob:example.com> hi\n\nSalut',
      'm.relates_to': {
        'm.in_reply_to': {'event_id': r'$parent'},
      },
    }).translatableMessage;

    expect(message.text, 'Salut');
  });

  test('an HTML message sends its plain body', () {
    final message = eventWith({
      'msgtype': MessageTypes.Text,
      'body': 'Hallo',
      'format': 'org.matrix.custom.html',
      'formatted_body': '<b>Hallo</b>',
    }).translatableMessage;

    expect(message.text, 'Hallo');
  });
}
