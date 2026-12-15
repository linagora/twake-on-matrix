import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:matrix/encryption/utils/outbound_group_session.dart';
import 'package:matrix/matrix.dart';
import 'package:mockito/annotations.dart';
import 'package:mockito/mockito.dart';
// ignore: implementation_imports
import 'package:matrix/src/models/timeline_chunk.dart';
// ignore: implementation_imports
import 'package:matrix/src/utils/cached_stream_controller.dart';
import 'package:twake_chat/data/assistant/datasources_impl/matrix_assistant_answer_source.dart';
import 'package:twake_chat/data/assistant/models/question_message_reader.dart';
import 'package:twake_chat/domain/assistant/policy/open_question_policy.dart';
import 'package:twake_chat/domain/assistant/exceptions/assistant_exception.dart';
import 'package:twake_chat/domain/services/message_splitter.dart';
import 'package:twake_chat/domain/services/room_send_queue_service.dart';
import 'package:twake_chat/domain/usecase/room/send_text_message_interactor.dart';

import '../../fake_client.dart';
import '../../lenient_database.dart';
import 'matrix_assistant_answer_source_test.mocks.dart';

const _roomId = '!assistant:example.com';
const _transactionId = r'assistant-answer-$q1';

enum _Refusal {
  unknown(500, 'M_UNKNOWN'),
  forbidden(403, 'M_FORBIDDEN');

  const _Refusal(this.status, this.errcode);

  final int status;
  final String errcode;

  http.Response get response =>
      http.Response(jsonEncode({'errcode': errcode, 'error': 'no'}), status);
}

Future<void> _sendAnswer(
  MatrixAssistantAnswerSource source, {
  String roomId = _roomId,
}) async {
  final sending = await source.send(
    roomId: roomId,
    text: 'yes',
    transactionId: _transactionId,
  );
  await sending.sent;
}

Future<void> _expectNotSent(Future<void> sending) =>
    expectLater(sending, throwsA(isA<AssistantAnswerNotSent>()));

Client _clientWhoseSendThrows() {
  final room = MockRoom();
  when(
    room.sendTextEvent(any, txid: anyNamed('txid')),
  ).thenThrow(StateError('signed out while sending'));
  final client = MockMatrixClient();
  when(client.getRoomById(any)).thenReturn(room);
  when(client.onTimelineEvent).thenReturn(CachedStreamController<Event>());
  when(room.client).thenReturn(client);
  return client;
}

class _EncryptingDatabase extends LenientDatabase {
  @override
  Future<OutboundGroupSession?> getOutboundGroupSession(
    String roomId,
    String userId,
  ) async => null;

  @override
  Future<List<User>> getUsers(Room room) async => [];
}

@GenerateNiceMocks([MockSpec<Client>(as: #MockMatrixClient), MockSpec<Room>()])
void main() {
  late List<http.Request> sends;
  late List<http.Response> answers;
  late bool serverAnswers;
  late Client client;

  setUp(() async {
    sends = [];
    answers = [];
    serverAnswers = true;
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
      if (!serverAnswers) return Completer<http.Response>().future;
      return answers.isEmpty
          ? http.Response(jsonEncode({'event_id': r'$sent'}), 200)
          : answers.removeAt(0);
    });
  });

  Future<void> send({String roomId = _roomId}) =>
      _sendAnswer(MatrixAssistantAnswerSource(client), roomId: roomId);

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
      _transactionId,
    ]);
    expect(jsonDecode(sends.single.body), {
      'msgtype': MessageTypes.Text,
      'body': 'yes',
    });
  });

  test('a retry asks the homeserver for the same transaction', () async {
    answers.add(_Refusal.unknown.response);

    await _expectNotSent(send());
    await send();

    expect(sends, hasLength(2));
    expect(sends.last.url, sends.first.url);
  });

  test('reports an answer the homeserver forbids', () async {
    answers.add(_Refusal.forbidden.response);

    await _expectNotSent(send());
  });

  test('reports a room the account does not have', () async {
    await _expectNotSent(send(roomId: '!other:example.com'));
    expect(sends, isEmpty);
  });

  test('reports an account that is signed out', () async {
    await _expectNotSent(_sendAnswer(const MatrixAssistantAnswerSource(null)));
  });

  test('reports an error thrown while the answer is sent', () async {
    await _expectNotSent(
      _sendAnswer(MatrixAssistantAnswerSource(_clientWhoseSendThrows())),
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
      _transactionId,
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
      answers.add(_Refusal.unknown.response);

      await _expectNotSent(send());
      await pumpEventQueue();
      expect(isOpen(), isTrue);

      await send();
      await pumpEventQueue();

      expect(isOpen(), isFalse);
      expect(timeline.events.map((event) => event.eventId), [r'$sent', r'$q1']);
    },
  );

  test(
    'a text typed after an answer the server never takes still shows',
    () async {
      serverAnswers = false;
      final queue = RoomSendQueueService();
      final typed = client.onTimelineEvent.stream.firstWhere(
        (event) => event.body == 'typed' && event.status.isSending,
      );

      unawaited(
        queue.enqueue(
          _roomId,
          () => MatrixAssistantAnswerSource(
            client,
          ).send(roomId: _roomId, text: 'yes', transactionId: _transactionId),
        ),
      );
      unawaited(
        SendTextMessageInteractor(
          splitter: const MessageSplitter(maxLength: 100),
          sendQueue: queue,
        ).execute(room: client.getRoomById(_roomId)!, text: 'typed'),
      );

      await expectLater(typed.timeout(const Duration(seconds: 5)), completes);
    },
  );
}
