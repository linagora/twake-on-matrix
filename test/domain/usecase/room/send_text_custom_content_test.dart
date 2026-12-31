// ignore_for_file: depend_on_referenced_packages

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/encryption/utils/outbound_group_session.dart';
import 'package:matrix/encryption/utils/stored_inbound_group_session.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/domain/services/message_splitter.dart';
import 'package:twake_chat/domain/services/room_send_queue_service.dart';
import 'package:twake_chat/domain/usecase/room/send_text_message_interactor.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/thread/thread_send_target.dart';

import '../../../fake_client.dart';
import '../../../lenient_database.dart';

const _roomId = '!1234:fakeServer.notExisting';

const _custom = <String, Object?>{
  'app.twake.chat.forwarded': <String, Object?>{},
  'app.twake.chat.silent': true,
};

const _staleTextKeys = <String, Object?>{
  'format': 'org.matrix.custom.html',
  'formatted_body': '<b>before</b>',
  'm.mentions': {
    'user_ids': ['@carol:example.com'],
  },
  'm.new_content': {'body': 'older', 'msgtype': 'm.text'},
  'org.matrix.msc1767.text': 'before',
};

class _EncryptingDatabase extends LenientDatabase {
  @override
  Future<List<User>> getUsers(Room room) async => [];

  @override
  Future<OutboundGroupSession?> getOutboundGroupSession(
    String roomId,
    String userId,
  ) async => null;

  @override
  Future<StoredInboundGroupSession?> getInboundGroupSession(
    String roomId,
    String sessionId,
  ) async => null;
}

List<Map<String, Object?>> _sentContents(String type) => [
  for (final entry in FakeMatrixApi.calledEndpoints.entries)
    if (entry.key.contains('/send/$type/'))
      for (final body in entry.value)
        (jsonDecode(body as String) as Map).cast<String, Object?>(),
];

List<Map<String, Object?>> _sentMessages() => _sentContents('m.room.message');

void main() {
  late Room room;
  late SendTextMessageInteractor interactor;

  setUp(() async {
    final client = await getClient(database: _EncryptingDatabase());
    room = Room(client: client, id: _roomId, membership: Membership.join);
    interactor = SendTextMessageInteractor(
      splitter: const MessageSplitter(maxLength: 12),
      sendQueue: RoomSendQueueService(),
    );
    FakeMatrixApi.calledEndpoints.clear();
  });

  Event message(Map<String, Object?> content) => Event(
    type: EventTypes.Message,
    content: {'msgtype': MessageTypes.Text, 'body': 'before', ...content},
    eventId: r'$original',
    senderId: '@bob:example.com',
    originServerTs: DateTime.utc(2026, 12, 8),
    room: room,
  );

  test('every part of a split message carries the extra keys, the reply stays '
      'on the first one', () async {
    await interactor.execute(
      room: room,
      text: 'first words second words',
      inReplyTo: message(const {}),
      extraContent: _custom,
    );

    final sent = _sentMessages();
    expect(sent, hasLength(greaterThan(1)));
    for (final content in sent) {
      expect(content, containsPair('app.twake.chat.silent', true));
      expect(content, containsPair('app.twake.chat.forwarded', isEmpty));
    }
    expect(sent.first, contains('m.relates_to'));
    expect(sent.skip(1), everyElement(isNot(contains('m.relates_to'))));
  });

  test('a typed command runs, the same text without commands is only '
      'sent', () async {
    var runs = 0;
    room.client.addCommand('try', (_, _) async {
      runs++;
      return null;
    });
    const text = '/try it';

    await interactor.execute(room: room, text: text);
    expect(runs, 1);
    expect(_sentMessages(), isEmpty);

    await interactor.execute(room: room, text: text, runsCommands: false);
    expect(runs, 1);
    expect(_sentMessages().single['body'], text);
  });

  test('a thread message keeps its thread with extra keys', () async {
    await interactor.execute(
      room: room,
      text: 'in thread',
      thread: const ThreadSendTarget(
        rootEventId: r'$root',
        lastEventId: r'$last',
      ),
      extraContent: _custom,
    );

    final content = _sentMessages().single;
    expect(content, containsPair('app.twake.chat.silent', true));
    expect(content['m.relates_to'], {
      'rel_type': 'm.thread',
      'event_id': r'$root',
      'is_falling_back': true,
      'm.in_reply_to': {'event_id': r'$last'},
    });
  });

  test('a mention in the extra keys joins those of the text and the '
      'reply', () async {
    const bot = {
      'm.mentions': {
        'user_ids': ['@bot:example.com'],
      },
    };
    await interactor.execute(room: room, text: '!status', extraContent: bot);
    await interactor.execute(
      room: room,
      text: '!a @me:b.c',
      inReplyTo: message(const {}),
      extraContent: bot,
    );

    expect(
      [for (final content in _sentMessages()) content['m.mentions']],
      [
        {
          'user_ids': ['@bot:example.com'],
        },
        {
          'user_ids': ['@me:b.c', '@bob:example.com', '@bot:example.com'],
        },
      ],
    );
  });

  test('extra keys never replace the text', () async {
    await interactor.execute(
      room: room,
      text: 'real text',
      extraContent: const {'body': 'other', 'msgtype': 'm.notice'},
    );

    expect(_sentMessages().single, {'body': 'real text', 'msgtype': 'm.text'});
  });

  test('an edit keeps the keys of the message in m.new_content', () async {
    await interactor.execute(
      room: room,
      text: 'after',
      editEvent: message(_custom),
    );

    final content = _sentMessages().single;
    expect(content['m.new_content'], {
      'msgtype': 'm.text',
      'body': 'after',
      ..._custom,
    });
    expect(content['body'], '* after');
  });

  test('an edit takes the extra keys over those of the message', () async {
    await interactor.execute(
      room: room,
      text: 'after',
      editEvent: message(_custom),
      extraContent: const {'app.twake.chat.silent': false},
    );

    expect(
      _sentMessages().single['m.new_content'],
      containsPair('app.twake.chat.silent', false),
    );
  });

  test('an edit does not carry over what described the old text', () async {
    await interactor.execute(
      room: room,
      text: 'after',
      editEvent: message(_staleTextKeys),
    );

    expect(_sentMessages().single['m.new_content'], {
      'msgtype': 'm.text',
      'body': 'after',
    });
  });

  for (final (name, key, value) in const [
    ('a video call invitation', 'call_url', 'https://meet.example.com/abc'),
    ('a call thread opener', 'app.twake.chat.call_thread', true),
  ]) {
    test('an edit of $name drops its call key and keeps the others', () async {
      await interactor.execute(
        room: room,
        text: 'after',
        editEvent: message({key: value, ..._custom}),
      );

      expect(_sentMessages().single['m.new_content'], {
        'msgtype': 'm.text',
        'body': 'after',
        ..._custom,
      });
      expect(_sentMessages().single, isNot(contains(key)));
    });
  }

  test('a second edit keeps the keys of the current version, not of the '
      'original message', () async {
    await interactor.execute(
      room: room,
      text: 'third',
      editEvent: message(_custom),
      editVersion: message(const {
        'm.new_content': {
          'msgtype': 'm.text',
          'body': 'second',
          'app.twake.chat.silent': false,
        },
        'm.relates_to': {'rel_type': 'm.replace', 'event_id': r'$original'},
      }),
    );

    final content = _sentMessages().single;
    expect(content['m.new_content'], {
      'msgtype': 'm.text',
      'body': 'third',
      'app.twake.chat.silent': false,
    });
    expect(content['m.relates_to'], containsPair('event_id', r'$original'));
  });

  test(
    'an edit of a bot command drops the command and its arguments',
    () async {
      await interactor.execute(
        room: room,
        text: '!gif a dog',
        editEvent: message({
          ..._custom,
          'org.matrix.msc4332.command': {
            'syntax': 'gif {search}',
            'arguments': {'search': 'a cat'},
          },
        }),
      );

      expect(_sentMessages().single['m.new_content'], {
        'msgtype': 'm.text',
        'body': '!gif a dog',
        ..._custom,
      });
    },
  );

  test('a command runs as a command and takes no extra keys', () async {
    await interactor.execute(
      room: room,
      text: '/me waves',
      extraContent: _custom,
    );

    expect(_sentMessages().single, {'msgtype': 'm.emote', 'body': 'waves'});
  });

  test('in an encrypted room the keys are inside the encrypted payload of the '
      'message and of its edit', () async {
    room.client.rooms.add(room);
    room.setState(
      Event(
        type: EventTypes.Encryption,
        content: {'algorithm': AlgorithmTypes.megolmV1AesSha2},
        stateKey: '',
        eventId: r'$encryption',
        senderId: room.client.userID!,
        originServerTs: DateTime.utc(2026, 12, 8),
        room: room,
      ),
    );

    await interactor.execute(room: room, text: 'secret', extraContent: _custom);
    await interactor.execute(
      room: room,
      text: 'changed',
      editEvent: message(_custom),
    );

    expect(_sentMessages(), isEmpty);
    final encrypted = _sentContents('m.room.encrypted');
    expect(encrypted, hasLength(2));
    expect(jsonEncode(encrypted), isNot(contains('app.twake.chat')));

    final decrypted = [
      for (final content in encrypted)
        room.client.encryption!.decryptRoomEventSync(
          Event(
            type: EventTypes.Encrypted,
            content: content,
            eventId: r'$wire',
            senderId: room.client.userID!,
            originServerTs: DateTime.utc(2026, 12, 8),
            room: room,
          ),
        ),
    ];
    expect(
      decrypted.first.content,
      containsPair('app.twake.chat.silent', true),
    );
    expect(
      decrypted.last.content['m.new_content'],
      containsPair('app.twake.chat.silent', true),
    );
  });
}
