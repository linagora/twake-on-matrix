import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:matrix/encryption/utils/outbound_group_session.dart';
import 'package:matrix/matrix.dart';
// ignore: implementation_imports
import 'package:matrix/src/models/timeline_chunk.dart';
import 'package:twake_chat/data/assistant/datasources_impl/matrix_assistant_answer_source.dart';
import 'package:twake_chat/data/assistant/models/question_message_reader.dart';
import 'package:twake_chat/domain/assistant/policy/open_question_policy.dart';
import 'package:twake_chat/domain/assistant/exceptions/assistant_exception.dart';

import '../../fake_client.dart';
import '../../lenient_database.dart';

const _roomId = '!assistant:example.com';

class _EncryptingDatabase extends LenientDatabase {
  @override
  Future<OutboundGroupSession?> getOutboundGroupSession(
    String roomId,
    String userId,
  ) async => null;

  @override
  Future<List<User>> getUsers(Room room) async => [];
}

class _BrokenRoom extends Fake implements Room {
  @override
  Future<String?> sendTextEvent(
    String message, {
    String? txid,
    Event? inReplyTo,
    String? editEventId,
    bool parseMarkdown = true,
    bool parseCommands = true,
    String msgtype = MessageTypes.Text,
    String? threadRootEventId,
    String? threadLastEventId,
    StringBuffer? commandStdout,
    bool addMentions = true,
    bool displayPendingEvent = true,
  }) => throw StateError('signed out while sending');
}

class _ClientWithBrokenRoom extends Fake implements Client {
  @override
  Room? getRoomById(String id) => _BrokenRoom();
}

void main() {
  late List<http.Request> sends;
  late List<http.Response> answers;
  late Client client;

  setUp(() async {
    sends = [];
    answers = [];
    final server = FakeMatrixApi();
    client = await getClient(database: _EncryptingDatabase());
    client.backgroundSync = false;
    FakeMatrixApi.client = client;
    client.rooms.add(
      Room(id: _roomId, client: client, membership: Membership.join),
    );
    client.httpClient = MockClient((request) async {
      if (!request.url.pathSegments.contains('send')) {
        return http.Response.fromStream(
          await server.send(
            http.Request(request.method, request.url)
              ..headers.addAll(request.headers)
              ..body = request.body,
          ),
        );
      }
      sends.add(request);
      return answers.isEmpty
          ? http.Response(jsonEncode({'event_id': r'$sent'}), 200)
          : answers.removeAt(0);
    });
  });

  Future<void> send({String text = 'yes', String roomId = _roomId}) =>
      MatrixAssistantAnswerSource(client).send(
        roomId: roomId,
        text: text,
        transactionId: r'assistant-answer-$q1',
      );

  http.Response refused(int status, String errcode) =>
      http.Response(jsonEncode({'errcode': errcode, 'error': 'no'}), status);

  test('sends a plain text message under the transaction id', () async {
    await send();

    expect(sends.single.url.pathSegments, [
      '_matrix',
      'client',
      'v3',
      'rooms',
      _roomId,
      'send',
      EventTypes.Message,
      r'assistant-answer-$q1',
    ]);
    expect(jsonDecode(sends.single.body), {
      'msgtype': MessageTypes.Text,
      'body': 'yes',
    });
  });

  test('a retry asks the homeserver for the same transaction', () async {
    answers.add(refused(500, 'M_UNKNOWN'));

    await expectLater(send(), throwsA(isA<AssistantAnswerNotSent>()));
    await send();

    expect(sends, hasLength(2));
    expect(sends.last.url, sends.first.url);
  });

  test('reports an answer the homeserver forbids', () async {
    answers.add(refused(403, 'M_FORBIDDEN'));

    await expectLater(send(), throwsA(isA<AssistantAnswerNotSent>()));
  });

  test('reports a room the account does not have', () async {
    await expectLater(
      send(roomId: '!other:example.com'),
      throwsA(isA<AssistantAnswerNotSent>()),
    );
    expect(sends, isEmpty);
  });

  test('reports an account that is signed out', () async {
    await expectLater(
      const MatrixAssistantAnswerSource(null).send(
        roomId: _roomId,
        text: 'yes',
        transactionId: r'assistant-answer-$q1',
      ),
      throwsA(isA<AssistantAnswerNotSent>()),
    );
  });

  test('reports an error thrown while the answer is sent', () async {
    await expectLater(
      MatrixAssistantAnswerSource(_ClientWithBrokenRoom()).send(
        roomId: _roomId,
        text: 'yes',
        transactionId: r'assistant-answer-$q1',
      ),
      throwsA(isA<AssistantAnswerNotSent>()),
    );
  });

  test('encrypts the answer in an encrypted room', () async {
    client
        .getRoomById(_roomId)!
        .setState(
          StrippedStateEvent(
            type: EventTypes.Encryption,
            senderId: client.userID!,
            stateKey: '',
            content: {'algorithm': AlgorithmTypes.megolmV1AesSha2},
          ),
        );

    await send();

    final request = sends.single;
    expect(request.url.pathSegments.sublist(6), [
      EventTypes.Encrypted,
      r'assistant-answer-$q1',
    ]);
    expect(jsonDecode(request.body), contains('ciphertext'));
    expect(request.body, isNot(contains('yes')));
  });

  test(
    'a failed answer leaves the question open, its retry closes it',
    () async {
      const assistant = '@assistant:example.com';
      final room = client.getRoomById(_roomId)!;
      final timeline = Timeline(
        room: room,
        chunk: TimelineChunk(
          events: [
            Event(
              room: room,
              eventId: r'$q1',
              senderId: assistant,
              type: EventTypes.Message,
              originServerTs: DateTime.now(),
              content: {
                'msgtype': MessageTypes.Text,
                'body': 'Ok?',
                'app.twake.assistant.question': {
                  'id': 'q1',
                  'expires_ts': DateTime.now()
                      .add(const Duration(hours: 1))
                      .millisecondsSinceEpoch,
                },
              },
            ),
          ],
        ),
      );
      addTearDown(timeline.cancelSubscriptions);
      bool isOpen() =>
          const OpenQuestionPolicy().find(
            newestFirst: const QuestionMessageReader().read(timeline),
            ownUserId: client.userID!,
            askerIds: {assistant},
            now: DateTime.now(),
          ) !=
          null;
      answers.add(refused(500, 'M_UNKNOWN'));

      await expectLater(send(), throwsA(isA<AssistantAnswerNotSent>()));
      await pumpEventQueue();
      expect(isOpen(), isTrue);

      await send();
      await pumpEventQueue();

      expect(isOpen(), isFalse);
      expect(timeline.events.map((event) => event.eventId), [r'$sent', r'$q1']);
    },
  );
}
