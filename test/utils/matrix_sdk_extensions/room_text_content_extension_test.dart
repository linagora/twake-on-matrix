import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/room_text_content_extension.dart';

import '../../fake_client.dart';
import '../../lenient_database.dart';

class _CapturingRoom extends Room {
  _CapturingRoom({required super.id, required super.client});

  final sent = <Map<String, Object?>>[];

  @override
  Future<String?> sendEvent(
    Map<String, dynamic> content, {
    String type = EventTypes.Message,
    String? txid,
    Event? inReplyTo,
    String? editEventId,
    String? threadRootEventId,
    String? threadLastEventId,
    bool displayPendingEvent = true,
  }) async {
    sent.add({
      'content': content,
      'type': type,
      'inReplyTo': inReplyTo?.eventId,
      'editEventId': editEventId,
      'threadRootEventId': threadRootEventId,
      'threadLastEventId': threadLastEventId,
    });
    return r'$sent';
  }
}

const _texts = [
  'plain text',
  '**bold** and _italic_',
  'first line\nsecond line',
  '> a quote\n\n- an item',
  'see https://example.org/a_b_c',
  'hello @room',
  '@room @room',
  'hi @bob:example.org and @bob:example.org, not @admin:fakeServer',
  'hi @[Carol Doe] and @nobody',
  '@bob:example.org @bob:example.org',
  r'a < b && c > d $x$',
];

void main() {
  late _CapturingRoom room;

  setUpAll(() async {
    final client = await getClient(database: LenientDatabase());
    room = _CapturingRoom(id: '!room:example.org', client: client);
    room.setState(
      Event(
        type: EventTypes.RoomMember,
        content: {'membership': 'join', 'displayname': 'Carol Doe'},
        stateKey: '@carol:example.org',
        senderId: '@carol:example.org',
        eventId: r'$member',
        originServerTs: DateTime.utc(2026, 12, 8),
        room: room,
      ),
    );
  });

  setUp(() => room.sent.clear());

  Event replied() => Event(
    type: EventTypes.Message,
    content: {'msgtype': MessageTypes.Text, 'body': 'quoted'},
    eventId: r'$replied',
    senderId: '@bob:example.org',
    originServerTs: DateTime.utc(2026, 12, 8),
    room: room,
  );

  for (final withReply in [false, true]) {
    for (final text in _texts) {
      test('with extra keys, "$text"${withReply ? ' as a reply' : ''} is sent '
          'as the SDK sends it, plus the keys', () async {
        final inReplyTo = withReply ? replied() : null;
        await room.sendTextEvent(
          text,
          inReplyTo: inReplyTo,
          parseCommands: false,
          threadRootEventId: r'$root',
          threadLastEventId: r'$last',
        );
        await room.sendTextEventWithContent(
          text,
          extraContent: const {'app.twake.chat.silent': true},
          parseCommands: false,
          inReplyTo: inReplyTo,
          threadRootEventId: r'$root',
          threadLastEventId: r'$last',
        );

        final expected = room.sent.first;
        expect(room.sent.last, {
          ...expected,
          'content': {
            ...expected['content']! as Map<String, Object?>,
            'app.twake.chat.silent': true,
          },
        });
      });
    }
  }

  test('the display name of a member is mentioned by its user id', () async {
    await room.sendTextEventWithContent(
      'hi @[Carol Doe]',
      extraContent: const {'app.twake.chat.silent': true},
      parseCommands: false,
    );

    expect(
      room.sent.single['content'],
      containsPair('m.mentions', {
        'user_ids': ['@carol:example.org'],
      }),
    );
  });
}
