import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/event_extension.dart';

import '../../fake_client.dart';

void main() {
  late Room room;
  const i18n = MatrixDefaultLocalizations();
  const alice = '@alice:example.org';
  const admin = '@admin:fakeServer';
  const name = 'plan.png';
  const caption = 'Here is the plan, can you validate it before noon?';
  const twoLines = 'Here is the plan.\nCan you validate it before noon?';
  const captioned = {'body': caption, 'filename': name};
  const quote = '> <@bob:example.org> the plan?\n\n';
  const reply = {
    'm.in_reply_to': {'event_id': r'$question:example.org'},
  };
  const removal = {
    'redacted_because': {
      'type': EventTypes.Redaction,
      'content': <String, Object?>{},
      'event_id': r'$redaction',
      'sender': alice,
      'origin_server_ts': 2000,
    },
  };

  Event media(
    String msgtype,
    Map<String, Object?> content, {
    String sender = alice,
    Map<String, Object?>? unsigned,
  }) => Event(
    content: {'msgtype': msgtype, 'url': 'mxc://example.org/abc', ...content},
    type: EventTypes.Message,
    eventId: r'$media:example.org',
    senderId: sender,
    originServerTs: DateTime.fromMillisecondsSinceEpoch(1894270481925),
    unsigned: unsigned,
    room: room,
  );

  Event image(Map<String, Object?> content) =>
      media(MessageTypes.Image, content);

  Event captionEdit(
    String newCaption, {
    bool outerFilename = true,
    bool newFilename = true,
  }) => image({
    'body': '* $newCaption',
    if (outerFilename) 'filename': name,
    'm.new_content': {
      'msgtype': MessageTypes.Image,
      'body': newCaption,
      if (newFilename) 'filename': name,
    },
    'm.relates_to': {
      'rel_type': RelationshipTypes.edit,
      'event_id': r'$media:example.org',
    },
  });

  void knownMember(String userId, String displayName) => room.setState(
    Event(
      content: {'membership': 'join', 'displayname': displayName},
      type: EventTypes.RoomMember,
      stateKey: userId,
      eventId: r'$member:example.org',
      senderId: userId,
      originServerTs: DateTime.fromMillisecondsSinceEpoch(1000),
      room: room,
    ),
  );

  setUpAll(() async {
    room = Room(id: '!room:example.org', client: await getClient());
    // The sender is known: its name is read from memory, not requested.
    knownMember(alice, 'Alice Liddell');
    knownMember(admin, 'Admin');
  });

  group('Event.mediaCaption', () {
    test('is the body of an image sent with a caption', () {
      expect(image(captioned).mediaCaption, caption);
    });

    test('is the body of a video or a file sent with a caption', () {
      for (final msgtype in [MessageTypes.Video, MessageTypes.File]) {
        final event = media(msgtype, captioned);

        expect(event.mediaCaption, caption, reason: msgtype);
      }
    });

    test('is null when the body is the file name', () {
      expect(image({'body': name, 'filename': name}).mediaCaption, isNull);
    });

    test('is null without a filename field, as Element sends images', () {
      expect(image({'body': name}).mediaCaption, isNull);
    });

    test('is null without a filename field, whatever the body says', () {
      expect(image({'body': caption}).mediaCaption, isNull);
    });

    test('is null for an image sent without a caption', () {
      expect(image({'body': '', 'filename': name}).mediaCaption, isNull);
    });

    test('is null for a text message', () {
      final event = media(MessageTypes.Text, {'body': caption});

      expect(event.mediaCaption, isNull);
    });

    test('is null for a removed image', () {
      final event = media(MessageTypes.Image, captioned, unsigned: removal);

      expect(event.redacted, isTrue);
      expect(event.mediaCaption, isNull);
    });

    test('keeps the lines of a caption written on several lines', () {
      final event = image({'body': twoLines, 'filename': name});

      expect(event.mediaCaption, twoLines);
    });

    test('drops the markdown of a caption, as for a text message', () {
      final event = image({'body': '**Plan** for noon', 'filename': name});

      expect(event.mediaCaption, 'Plan for noon');
    });

    test('is the text of a caption sent with a formatted body', () {
      final event = image({
        'body': 'Plan for noon',
        'format': 'org.matrix.custom.html',
        'formatted_body': '<strong>Plan</strong> for noon',
        'filename': name,
      });

      expect(event.mediaCaption, 'Plan for noon');
    });

    test('drops the quote of a reply sent with a caption', () {
      final event = image({
        'body': '$quote$caption',
        'filename': name,
        'm.relates_to': reply,
      });

      expect(event.mediaCaption, caption);
    });

    test('is null for a reply whose body is only the quote', () {
      final event = image({
        'body': quote,
        'filename': name,
        'm.relates_to': reply,
      });

      expect(event.mediaCaption, isNull);
    });

    test('is null for a reply whose text is only the file name', () {
      for (final filename in [name, '__init__.py']) {
        final event = image({
          'body': '$quote$filename',
          'filename': filename,
          'm.relates_to': reply,
        });

        expect(event.mediaCaption, isNull, reason: filename);
      }
    });

    test('reads what follows the quote of a thread message', () {
      for (final (text, shown) in [(caption, caption), (name, null)]) {
        final event = image({
          'body': '$quote$text',
          'filename': name,
          'm.relates_to': {
            'rel_type': RelationshipTypes.thread,
            'event_id': r'$root:example.org',
            'is_falling_back': true,
            ...reply,
          },
        });

        expect(event.mediaCaption, shown, reason: text);
      }
    });

    test('is a caption that only markdown tells from the file name', () {
      final event = image({'body': '**$name**', 'filename': name});

      expect(event.mediaCaption, name);
    });

    test('is the new caption of a caption edit', () {
      expect(captionEdit('new caption').mediaCaption, 'new caption');
    });

    test('is null when an edit removes the caption', () {
      expect(captionEdit('').mediaCaption, isNull);
    });

    test('is the new caption of an edit with the file name only inside', () {
      final event = captionEdit('new caption', outerFilename: false);

      expect(event.mediaCaption, 'new caption');
    });

    test('is null for an edit with the file name only outside', () {
      final event = captionEdit('new caption', newFilename: false);

      expect(event.mediaCaption, isNull);
    });

    test('is null when the file name reads as markdown', () {
      const script = '__init__.py';
      final event = image({'body': script, 'filename': script});

      expect(event.mediaCaption, isNull);
    });
  });

  group('Event.chatListMediaCaption', () {
    test('is the caption of an image', () {
      expect(image(captioned).chatListMediaCaption, caption);
    });

    test('puts a caption written on several lines on one line', () {
      final event = image({'body': twoLines, 'filename': name});

      expect(
        event.chatListMediaCaption,
        'Here is the plan. Can you validate it before noon?',
      );
    });

    test('is the new caption of an edit with the file name only inside', () {
      final event = captionEdit('new caption', outerFilename: false);

      expect(event.chatListMediaCaption, 'new caption');
    });

    test('is null when the image has no caption', () {
      final event = image({'body': name, 'filename': name});

      expect(event.chatListMediaCaption, isNull);
    });
  });

  group('Event.calcNotificationBody', () {
    test('is the caption of an image sent with a caption', () async {
      expect(await image(captioned).calcNotificationBody(i18n), caption);
    });

    test('is the caption of a video or a file sent with a caption', () async {
      for (final msgtype in [MessageTypes.Video, MessageTypes.File]) {
        final event = media(msgtype, captioned);

        expect(await event.calcNotificationBody(i18n), caption);
      }
    });

    test('keeps the lines of a caption written on several lines', () async {
      final event = image({'body': twoLines, 'filename': name});

      expect(await event.calcNotificationBody(i18n), twoLines);
    });

    test('says a picture was sent when the image has no caption', () async {
      final withoutCaption = [
        {'body': '', 'filename': name},
        {'body': name, 'filename': name},
        {'body': name},
      ];

      for (final content in withoutCaption) {
        final body = await image(content).calcNotificationBody(i18n);

        expect(body, 'Alice Liddell sent a picture', reason: '$content');
      }
    });

    test('says a video or a file was sent when it has no caption', () async {
      final video = media(MessageTypes.Video, {'body': name});
      final file = media(MessageTypes.File, {'body': '', 'filename': name});

      expect(
        await video.calcNotificationBody(i18n),
        'Alice Liddell sent a video',
      );
      expect(
        await file.calcNotificationBody(i18n),
        'Alice Liddell sent a file',
      );
    });

    test('does not give the caption of a removed image', () async {
      final event = media(MessageTypes.Image, captioned, unsigned: removal);

      final body = await event.calcNotificationBody(i18n);

      expect(body, isNot(contains(caption)));
    });

    test('puts the name of the sender before a caption in a group', () async {
      final body = await image(
        captioned,
      ).calcNotificationBody(i18n, withSenderNamePrefix: true);

      expect(body, 'Alice Liddell: $caption');
    });

    test('puts You before the caption of an own image', () async {
      final event = media(MessageTypes.Image, captioned, sender: admin);

      final body = await event.calcNotificationBody(
        i18n,
        withSenderNamePrefix: true,
      );

      expect(body, 'You: $caption');
    });

    test('puts no name before what an image without caption says', () async {
      final event = image({'body': name, 'filename': name});

      final body = await event.calcNotificationBody(
        i18n,
        withSenderNamePrefix: true,
      );

      expect(body, 'Alice Liddell sent a picture');
    });

    test('is still the text of a text message', () async {
      final event = media(MessageTypes.Text, {'body': twoLines});

      expect(await event.calcNotificationBody(i18n), twoLines);
      expect(
        await event.calcNotificationBody(i18n, withSenderNamePrefix: true),
        'Alice Liddell: $twoLines',
      );
    });
  });
}
