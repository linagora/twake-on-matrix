import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/data/scheduled_message/datasources_impl/scheduled_message_source_impl.dart';
import 'package:twake_chat/domain/scheduled_message/entities/scheduled_message.dart';
import 'package:twake_chat/domain/scheduled_message/exceptions/scheduled_message_exception.dart';

import '../../../fake_client.dart';

const _roomId = '!room:hs.test';
const _me = '@me:hs.test';
const _bob = '@bob:hs.test';
final _now = DateTime.utc(2026, 12, 8, 12);
final _later = _now.add(const Duration(hours: 1));

class _Database extends MockDatabase {
  ({Map<String, Object?> content, DateTime savedAt})? cached;

  @override
  Future<({Map<String, Object?> content, DateTime savedAt})?>
  getCustomCacheObject(String cacheKey) async => cached;

  @override
  Future<void> cacheCustomObject(
    String cacheKey,
    Map<String, Object?> content, {
    DateTime? savedAt,
  }) async {}

  @override
  Future<Event?> getEventById(String eventId, Room room) async => null;
}

class _Server {
  var isSupported = true;
  var knowsDelayedEventEndpoint = true;
  http.Response? scheduleResponse;
  http.Response? actionResponse;
  var listPages = <Object?>[
    {'delayed_events': <Object?>[]},
  ];
  Map<String, Object?>? repliedContent;
  final requests = <http.Request>[];
  var isOffline = false;
  void Function()? onVersions;
  void Function()? onUnrecognized;
  var isRepliedGone = false;
  ({String method, String path, Future<http.Response> Function() answer})?
  failingCall;

  List<http.Request> get writes => [
    for (final request in requests)
      if (request.method != 'GET') request,
  ];

  Map<String, Object?> bodyOf(http.Request request) =>
      jsonDecode(request.body) as Map<String, Object?>;

  Future<http.Response> handle(http.Request request) async {
    requests.add(request);
    if (isOffline) throw http.ClientException('offline');
    final path = request.url.path;
    if (failingCall case final call?
        when call.method == request.method && path.contains(call.path)) {
      return call.answer();
    }
    if (path.endsWith('/versions')) {
      onVersions?.call();
      return _json({
        'versions': ['v1.11'],
        'unstable_features': {'org.matrix.msc4140': isSupported},
      });
    }
    if (path.contains('/event/')) {
      if (isRepliedGone) return _json({'errcode': 'M_NOT_FOUND'}, 404);
      return _json({
        'event_id': r'$replied',
        'room_id': _roomId,
        'sender': _bob,
        'type': 'm.room.message',
        'origin_server_ts': 1,
        'content': repliedContent ?? {'msgtype': 'm.text', 'body': 'hi'},
      });
    }
    if (request.method == 'GET') {
      if (requests.length > 5) return _json({'errcode': 'M_UNKNOWN'}, 500);
      final from = int.parse(request.url.queryParameters['from'] ?? '0');
      return _json(listPages[from]);
    }
    if (path.contains('/delayed_events/')) {
      return actionResponse ?? _json(<String, Object?>{});
    }
    if (path.contains('/delayed_event/') && !knowsDelayedEventEndpoint) {
      onUnrecognized?.call();
      return _json({'errcode': 'M_UNRECOGNIZED'}, 404);
    }
    return scheduleResponse ?? _json({'delay_id': 'new'});
  }

  static http.Response _json(Object? body, [int status = 200]) =>
      http.Response(jsonEncode(body), status);
}

http.Response _error(int status, Map<String, Object?> body) =>
    http.Response(jsonEncode(body), status);

Map<String, Object?> _delayed({
  String id = 'a',
  String roomId = _roomId,
  String type = 'm.room.message',
  Object? stateKey,
  Object? delay = 60000,
  Object? since = 1000,
  Object? content = const {'msgtype': 'm.text', 'body': 'hello'},
}) => {
  'delay_id': id,
  'room_id': roomId,
  'type': type,
  'state_key': ?stateKey,
  'delay_ms': delay,
  'delayed_since_ts': since,
  'content': content,
};

ScheduledMessage _message({
  Map<String, Object?> content = const {'msgtype': 'm.text', 'body': 'hello'},
  String text = 'hello',
}) => ScheduledMessage(
  id: 'old',
  roomId: _roomId,
  text: text,
  sendAt: _later,
  content: content,
);

void main() {
  late _Server server;
  late Client client;
  late _Database database;
  late Room room;
  late ScheduledMessageSourceImpl source;
  late DateTime now;

  setUp(() {
    now = _now;
    server = _Server();
    database = _Database();
    client =
        Client(
            'test',
            database: database,
            httpClient: MockClient(server.handle),
          )
          ..homeserver = Uri.parse('https://hs.test')
          ..accessToken = 'token'
          ..setUserId(_me);
    room = Room(id: _roomId, client: client, membership: Membership.join);
    room.setState(
      StrippedStateEvent(
        type: EventTypes.RoomMember,
        senderId: _bob,
        stateKey: _bob,
        content: {'membership': 'join', 'displayname': 'Bob'},
      ),
    );
    client.rooms.add(room);
    source = ScheduledMessageSourceImpl(client, clock: () => now);
  });

  void encrypt() => room.setState(
    StrippedStateEvent(
      type: EventTypes.Encryption,
      senderId: _me,
      stateKey: '',
      content: <String, Object?>{},
    ),
  );

  Future<String> schedule({String text = 'hello', String? replyTo}) =>
      source.schedule(
        roomId: _roomId,
        text: text,
        sendAt: _later,
        replyToEventId: replyTo,
      );

  group('isSupported', () {
    test('is true when the homeserver advertises delayed events', () async {
      expect(await source.isSupported(), isTrue);
    });

    test('is false when it does not', () async {
      server.isSupported = false;
      expect(await source.isSupported(), isFalse);
    });

    test('fails with a typed error when the server cannot be asked', () async {
      server.isOffline = true;
      await expectLater(
        source.isSupported(),
        throwsA(isA<ScheduledMessageRequestFailed>()),
      );
    });
  });

  group('schedule', () {
    test('puts a delayed message event and returns its delay id', () async {
      expect(await schedule(), 'new');

      final request = server.writes.single;
      expect(request.method, 'PUT');
      expect(
        request.url.path,
        startsWith(
          '/_matrix/client/unstable/org.matrix.msc4140/rooms/'
          '!room%3Ahs.test/delayed_event/m.room.message/',
        ),
      );
      expect(request.headers['Authorization'], 'Bearer token');
      expect(server.bodyOf(request), {
        'delay_ms': 3600000,
        'content': {'msgtype': 'm.text', 'body': 'hello'},
      });
    });

    test('uses the send endpoint on a server without the new one', () async {
      server.knowsDelayedEventEndpoint = false;

      expect(await schedule(), 'new');

      final request = server.writes.last;
      expect(
        request.url.path,
        startsWith(
          '/_matrix/client/v3/rooms/!room%3Ahs.test/send/m.room.message/',
        ),
      );
      expect(request.url.queryParameters, {
        'org.matrix.msc4140.delay': '3600000',
      });
      expect(server.bodyOf(request), {'msgtype': 'm.text', 'body': 'hello'});
    });

    test('does not use the send endpoint after another refusal', () async {
      server.scheduleResponse = _error(403, {'errcode': 'M_FORBIDDEN'});

      await expectLater(
        schedule(),
        throwsA(isA<ScheduledMessageRequestFailed>()),
      );
      expect(server.writes, hasLength(1));
    });

    test('formats markdown and mentions like a normal send', () async {
      await schedule(text: '**hi** @Bob @room $_me');

      final content =
          server.bodyOf(server.writes.single)['content']!
              as Map<String, Object?>;
      expect(content['format'], 'org.matrix.custom.html');
      expect(content['formatted_body'], contains('<strong>hi</strong>'));
      expect(content['m.mentions'], {
        'room': true,
        'user_ids': [_bob],
      });
    });

    test('mentions the member a hashed mention names', () async {
      for (final id in ['@bob1:hs.test', '@bob2:hs.test']) {
        room.setState(
          StrippedStateEvent(
            type: EventTypes.RoomMember,
            senderId: id,
            stateKey: id,
            content: {'membership': 'join', 'displayname': 'Bob Smith'},
          ),
        );
      }
      final first = room.getMention('@[Bob Smith]');
      final other = room.getParticipants().firstWhere(
        (user) => user.displayName == 'Bob Smith' && user.id != first,
      );

      await schedule(text: 'hi ${other.mention} there');

      final content =
          server.bodyOf(server.writes.single)['content']!
              as Map<String, Object?>;
      expect(other.mention, startsWith('@[Bob Smith]#'));
      expect(content['m.mentions'], {
        'user_ids': [other.id],
      });
      expect(content['formatted_body'], contains(other.id));
    });

    test('keeps the reply and mentions its sender', () async {
      await schedule(replyTo: r'$replied');

      expect(server.bodyOf(server.writes.single)['content'], {
        'msgtype': 'm.text',
        'body': 'hello',
        'm.mentions': {
          'user_ids': [_bob],
        },
        'm.relates_to': {
          'm.in_reply_to': {'event_id': r'$replied'},
        },
      });
    });

    test('refuses a reply to a message of a thread', () async {
      server.repliedContent = {
        'msgtype': 'm.text',
        'body': 'hi',
        'm.relates_to': {'rel_type': 'm.thread', 'event_id': r'$root'},
      };

      await expectLater(
        schedule(replyTo: r'$replied'),
        throwsA(isA<ScheduledMessageThreadNotSupported>()),
      );
      expect(server.writes, isEmpty);
    });

    test('sends /me as an emote', () async {
      client.addCommand('me', (_, _) async => null);

      await schedule(text: '/me waves');

      expect(server.bodyOf(server.writes.single)['content'], {
        'msgtype': 'm.emote',
        'body': 'waves',
      });
    });

    test('sends /me as an emote whatever its case', () async {
      client.addCommand('me', (_, _) async => null);

      await schedule(text: '/ME waves');

      expect(server.bodyOf(server.writes.single)['content'], {
        'msgtype': 'm.emote',
        'body': 'waves',
      });
    });

    test('does not take a text without a slash for a command', () async {
      client.addCommand('me', (_, _) async => null);

      await schedule(text: 'ame');

      expect(server.bodyOf(server.writes.single)['content'], {
        'msgtype': 'm.text',
        'body': 'ame',
      });
    });

    test('refuses any other command', () async {
      client.addCommand('leave', (_, _) async => null);

      await expectLater(
        schedule(text: '/leave'),
        throwsA(isA<ScheduledMessageCommandNotSupported>()),
      );
      expect(server.writes, isEmpty);
    });

    test('sends an unknown command as text', () async {
      await schedule(text: '/shrug ok');

      expect(server.bodyOf(server.writes.single)['content'], {
        'msgtype': 'm.text',
        'body': '/shrug ok',
      });
    });

    test('never sends anything for an encrypted room', () async {
      encrypt();

      await expectLater(
        schedule(),
        throwsA(isA<ScheduledMessageRoomEncrypted>()),
      );
      expect(server.writes, isEmpty);
    });

    test('never sends anything to a server without delayed events', () async {
      server.isSupported = false;

      await expectLater(
        schedule(),
        throwsA(isA<ScheduledMessagesUnsupported>()),
      );
      expect(server.writes, isEmpty);
    });

    test('asks the server again before it sends', () async {
      database.cached = (
        content: {
          'versions': ['v1.11'],
          'unstable_features': {'org.matrix.msc4140': true},
        },
        savedAt: DateTime.now(),
      );
      server.isSupported = false;

      await expectLater(
        schedule(),
        throwsA(isA<ScheduledMessagesUnsupported>()),
      );
      expect(server.writes, isEmpty);
    });

    test('sends nothing when the room is encrypted meanwhile', () async {
      server.onVersions = encrypt;

      await expectLater(
        schedule(),
        throwsA(isA<ScheduledMessageRoomEncrypted>()),
      );
      expect(server.writes, isEmpty);
    });

    test('skips the send endpoint when the room got encrypted', () async {
      server.knowsDelayedEventEndpoint = false;
      server.onUnrecognized = encrypt;

      await expectLater(
        schedule(),
        throwsA(isA<ScheduledMessageRoomEncrypted>()),
      );
      expect(server.writes, hasLength(1));
    });

    test('fails when the replied message cannot be read', () async {
      server.isRepliedGone = true;

      await expectLater(
        schedule(replyTo: r'$replied'),
        throwsA(isA<ScheduledMessageRequestFailed>()),
      );
      expect(server.writes, isEmpty);
    });

    test('refuses a room the account does not know', () async {
      client.rooms.clear();

      await expectLater(
        schedule(),
        throwsA(isA<ScheduledMessageRoomNotFound>()),
      );
      expect(server.writes, isEmpty);
    });

    test('refuses a time that is not in the future', () async {
      await expectLater(
        source.schedule(roomId: _roomId, text: 'hello', sendAt: _now),
        throwsA(isA<ScheduledMessageTimeInPast>()),
      );
      expect(server.writes, isEmpty);
    });

    test('counts the delay from after the support check', () async {
      server.onVersions = () => now = now.add(const Duration(seconds: 2));

      await schedule();

      expect(server.bodyOf(server.writes.single)['delay_ms'], 3598000);
    });

    test('refuses a time that passed during the support check', () async {
      server.onVersions = () => now = _later;

      await expectLater(schedule(), throwsA(isA<ScheduledMessageTimeInPast>()));
      expect(server.writes, isEmpty);
    });

    test('counts the delay again before the send endpoint', () async {
      server.knowsDelayedEventEndpoint = false;
      server.onUnrecognized = () => now = now.add(const Duration(seconds: 3));

      await schedule();

      expect(server.writes.last.url.queryParameters, {
        'org.matrix.msc4140.delay': '3597000',
      });
    });

    test('refuses a time that passed before the send endpoint', () async {
      server.knowsDelayedEventEndpoint = false;
      server.onUnrecognized = () => now = _later;

      await expectLater(schedule(), throwsA(isA<ScheduledMessageTimeInPast>()));
      expect(server.writes, hasLength(1));
    });

    test('fails when the server answers without a delay id', () async {
      server.scheduleResponse = _error(200, {'event_id': r'$sent'});

      await expectLater(
        schedule(),
        throwsA(isA<ScheduledMessageRequestFailed>()),
      );
    });

    test('fails with a typed error when offline', () async {
      server.isOffline = true;

      await expectLater(
        schedule(),
        throwsA(isA<ScheduledMessageRequestFailed>()),
      );
    });

    for (final body in <Map<String, Object?>>[
      {'errcode': 'M_DELAY_TOO_LARGE'},
      {'errcode': 'ORG.MATRIX.MSC4140_DELAY_TOO_LARGE'},
      {'errcode': 'M_DELAY_TOO_LARGE', 'org.matrix.msc4140.max_delay': 'soon'},
      {
        'errcode': 'M_UNKNOWN',
        'org.matrix.msc4140.errcode': 'M_MAX_DELAY_EXCEEDED',
      },
    ]) {
      test('reports a delay too long for $body', () async {
        server.scheduleResponse = _error(400, body);

        await expectLater(
          schedule(),
          throwsA(
            isA<ScheduledMessageDelayTooLong>().having(
              (error) => error.maxDelay,
              'maxDelay',
              isNull,
            ),
          ),
        );
      });
    }

    test('gives the longest delay when the server says it', () async {
      server.scheduleResponse = _error(400, {
        'errcode': 'M_UNKNOWN',
        'org.matrix.msc4140.errcode': 'M_MAX_DELAY_EXCEEDED',
        'org.matrix.msc4140.max_delay': 86400000,
      });

      await expectLater(
        schedule(),
        throwsA(
          isA<ScheduledMessageDelayTooLong>().having(
            (error) => error.maxDelay,
            'maxDelay',
            const Duration(days: 1),
          ),
        ),
      );
    });

    test('reports too many scheduled messages', () async {
      server.scheduleResponse = _error(429, {'errcode': 'M_LIMIT_EXCEEDED'});

      await expectLater(
        schedule(),
        throwsA(isA<ScheduledMessageLimitReached>()),
      );
    });
  });

  group('scheduleAgain', () {
    final content = {
      'msgtype': 'm.text',
      'body': 'hello',
      'm.mentions': {
        'user_ids': [_bob],
      },
      'app.custom': 'kept',
    };

    test('copies the content when only the time changes', () async {
      await source.scheduleAgain(_message(content: content), sendAt: _later);

      expect(server.bodyOf(server.writes.single)['content'], content);
    });

    test('rebuilds an edited text and keeps the relation', () async {
      await source.scheduleAgain(
        _message(
          content: {
            ...content,
            'm.relates_to': {
              'm.in_reply_to': {'event_id': r'$replied'},
            },
          },
        ),
        sendAt: _later,
        text: 'bye',
      );

      expect(server.bodyOf(server.writes.single)['content'], {
        'msgtype': 'm.text',
        'body': 'bye',
        'm.mentions': {
          'user_ids': [_bob],
        },
        'm.relates_to': {
          'm.in_reply_to': {'event_id': r'$replied'},
        },
      });
    });

    Future<Object?> mentionsAfterEdit(
      Object? mentions,
      String text, {
      Map<String, Object?>? relation,
    }) async {
      await source.scheduleAgain(
        _message(
          content: {
            ...content,
            'm.mentions': mentions,
            'm.relates_to': ?relation,
          },
        ),
        sendAt: _later,
        text: text,
      );
      final written = server.bodyOf(server.writes.single)['content'];
      return (written! as Map<String, Object?>)['m.mentions'];
    }

    test('mentions only who the edited text names', () async {
      final mentions = await mentionsAfterEdit({
        'room': true,
        'user_ids': ['@alice:hs.test'],
      }, 'bye @Bob');

      expect(mentions, {
        'user_ids': [_bob],
      });
    });

    test('drops a user and @room the edited text no longer names', () async {
      final mentions = await mentionsAfterEdit({
        'room': true,
        'user_ids': ['@alice:hs.test'],
      }, 'bye');

      expect(mentions, isNull);
    });

    test('still mentions the replied sender after an edit', () async {
      final mentions = await mentionsAfterEdit(
        {
          'room': true,
          'user_ids': ['@alice:hs.test', _bob],
        },
        'bye',
        relation: {
          'm.in_reply_to': {'event_id': r'$replied'},
        },
      );

      expect(mentions, {
        'user_ids': [_bob],
      });
    });

    for (final malformed in <Object>[
      'everyone',
      {
        'room': 'yes',
        'user_ids': [1],
      },
    ]) {
      test('drops malformed mentions $malformed of an edited one', () async {
        expect(await mentionsAfterEdit(malformed, 'bye'), isNull);
      });
    }

    test('is refused for a room the account does not know', () async {
      client.rooms.clear();

      await expectLater(
        source.scheduleAgain(_message(), sendAt: _later),
        throwsA(isA<ScheduledMessageRoomNotFound>()),
      );
      expect(server.writes, isEmpty);
    });

    test('is refused once the room is encrypted', () async {
      encrypt();

      await expectLater(
        source.scheduleAgain(_message(), sendAt: _later),
        throwsA(isA<ScheduledMessageRoomEncrypted>()),
      );
      expect(server.writes, isEmpty);
    });
  });

  group('list', () {
    Future<List<ScheduledMessage>> list() => source.list(_roomId);

    test('returns the messages of the room, next first', () async {
      server.listPages = [
        {
          'delayed_events': [
            _delayed(id: 'late', delay: 90000),
            _delayed(id: 'other', roomId: '!other:hs.test'),
          ],
          'next_batch': '1',
        },
        {
          'delayed_events': [_delayed(id: 'soon')],
        },
      ];

      final messages = await list();

      expect([for (final m in messages) m.id], ['soon', 'late']);
      expect(
        messages.first.sendAt,
        DateTime.fromMillisecondsSinceEpoch(61000, isUtc: true),
      );
      expect(messages.first.text, 'hello');
      expect(
        server.requests.last.url.path,
        '/_matrix/client/unstable/org.matrix.msc4140/delayed_events',
      );
    });

    test('stops when the server repeats a page token', () async {
      server.listPages = [
        {
          'delayed_events': [_delayed(id: 'a')],
          'next_batch': '1',
        },
        {'delayed_events': <Object?>[], 'next_batch': '1'},
      ];

      expect(await list(), hasLength(1));
      expect(server.requests, hasLength(2));
    });

    test('reads the former field names', () async {
      server.listPages = [
        {
          'scheduled': [
            {
              'delay_id': 'a',
              'room_id': _roomId,
              'type': 'm.room.message',
              'delay': 2000,
              'running_since': 1000,
              'content': {'msgtype': 'm.emote', 'body': 'waves'},
            },
          ],
        },
      ];

      final message = (await list()).single;

      expect(message.text, '/me waves');
      expect(message.sendAt.millisecondsSinceEpoch, 3000);
    });

    test('skips what is not a scheduled text message', () async {
      server.listPages = [
        {
          'delayed_events': [
            _delayed(id: 'state', stateKey: ''),
            _delayed(id: 'reaction', type: 'm.reaction'),
            _delayed(
              id: 'file',
              content: {'msgtype': 'm.file', 'body': 'a.pdf'},
            ),
            _delayed(id: 'no body', content: {'msgtype': 'm.text'}),
            _delayed(id: 'bad content', content: 'text'),
            _delayed(id: 'no delay', delay: null),
            _delayed(id: 'bad since', since: 'now'),
            _delayed(id: 'negative delay', delay: -1),
            _delayed(id: 'negative since', since: -1),
            _delayed(id: 'out of range', since: 8640000000000000),
            _delayed(id: ''),
            'not a map',
            _delayed(id: 'good'),
          ],
        },
      ];

      expect([for (final m in await list()) m.id], ['good']);
    });

    test('fails on an answer without a list', () async {
      server.listPages = [
        {'unexpected': true},
      ];

      await expectLater(list(), throwsA(isA<ScheduledMessageRequestFailed>()));
    });

    test('fails with a typed error when offline', () async {
      server.isOffline = true;

      await expectLater(list(), throwsA(isA<ScheduledMessageRequestFailed>()));
    });
  });

  group('cancel and send now', () {
    Map<String, Object?> action() => server.bodyOf(server.writes.single);

    test('cancel acts on the delayed event, encrypted room included', () async {
      encrypt();

      await source.cancel('old');

      expect(server.writes.single.url.pathSegments.last, 'old');
      expect(action(), {'action': 'cancel'});
    });

    test('send now acts on the delayed event', () async {
      await source.sendNow(_message());

      expect(server.writes.single.url.pathSegments.last, 'old');
      expect(action(), {'action': 'send'});
    });

    test('send now is refused once the room is encrypted', () async {
      encrypt();

      await expectLater(
        source.sendNow(_message()),
        throwsA(isA<ScheduledMessageRoomEncrypted>()),
      );
      expect(server.writes, isEmpty);
    });

    test('report a message that is no longer scheduled', () async {
      server.actionResponse = _error(404, {'errcode': 'M_NOT_FOUND'});

      await expectLater(
        source.cancel('old'),
        throwsA(isA<ScheduledMessageNotFound>()),
      );
    });

    test('do not take a rate limit for too many messages', () async {
      server.actionResponse = _error(429, {'errcode': 'M_LIMIT_EXCEEDED'});

      await expectLater(
        source.cancel('old'),
        throwsA(isA<ScheduledMessageRequestFailed>()),
      );
    });

    test('fail with a typed error otherwise', () async {
      server.actionResponse = _error(403, {'errcode': 'M_FORBIDDEN'});

      await expectLater(
        source.sendNow(_message()),
        throwsA(isA<ScheduledMessageRequestFailed>()),
      );
    });
  });

  group('a refused session or a timeout', () {
    final calls =
        <
          ({
            String name,
            String method,
            String path,
            Future<Object?> Function() run,
          })
        >[
          (
            name: 'list',
            method: 'GET',
            path: '/delayed_events',
            run: () => source.list(_roomId),
          ),
          (
            name: 'cancel',
            method: 'POST',
            path: '/delayed_events/',
            run: () => source.cancel('old'),
          ),
          (
            name: 'send now',
            method: 'POST',
            path: '/delayed_events/',
            run: () => source.sendNow(_message()),
          ),
          (
            name: 'schedule',
            method: 'PUT',
            path: '/delayed_event/',
            run: () => schedule(),
          ),
        ];
    final answers = <(String, Future<http.Response> Function())>[
      (
        '401 M_UNKNOWN_TOKEN',
        () async => _error(401, {'errcode': 'M_UNKNOWN_TOKEN'}),
      ),
      (
        '401 with soft_logout',
        () async =>
            _error(401, {'errcode': 'M_UNKNOWN_TOKEN', 'soft_logout': true}),
      ),
      ('a timeout', () async => throw TimeoutException('slow')),
    ];

    for (final call in calls) {
      for (final (label, answer) in answers) {
        test('${call.name} answered with $label is a failed request', () async {
          server.failingCall = (
            method: call.method,
            path: call.path,
            answer: answer,
          );

          await expectLater(
            call.run(),
            throwsA(isA<ScheduledMessageRequestFailed>()),
          );
          expect(
            server.requests.where(
              (request) =>
                  request.method == call.method &&
                  request.url.path.contains(call.path),
            ),
            hasLength(1),
          );
        });
      }
    }
  });
}
