// ignore_for_file: depend_on_referenced_packages

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:matrix/matrix.dart';
import 'package:twake_chat/domain/services/message_splitter.dart';
import 'package:twake_chat/domain/services/room_send_queue_service.dart';
import 'package:twake_chat/domain/usecase/room/send_text_message_interactor.dart';
import 'package:twake_chat/presentation/mixins/retry_text_message_mixin.dart';

import '../../fake_client.dart';
import '../../lenient_database.dart';

class _Retrier with RetryTextMessageMixin {}

class _Server extends http.BaseClient {
  final _api = FakeMatrixApi();
  final sent = <({String txid, Map<String, Object?> content})>[];
  bool refuses = false;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    if (!request.url.path.contains('/send/m.room.message/')) {
      return _api.send(request);
    }
    sent.add((
      txid: request.url.pathSegments.last,
      content: (jsonDecode((request as http.Request).body) as Map)
          .cast<String, Object?>(),
    ));
    return http.StreamedResponse(
      Stream.value(
        utf8.encode(
          jsonEncode(
            refuses
                ? {'errcode': 'M_UNKNOWN', 'error': 'refused'}
                : {'event_id': r'$sent'},
          ),
        ),
      ),
      refuses ? 400 : 200,
    );
  }
}

void main() {
  const custom = {'app.twake.chat.silent': true};

  late _Server server;
  late Room room;
  late SendTextMessageInteractor interactor;
  late List<Event> echoes;

  setUp(() async {
    server = _Server();
    final client = await getClient(
      database: LenientDatabase(),
      httpClient: server,
    );
    room = Room(
      client: client,
      id: '!room:example.org',
      membership: Membership.join,
    );
    echoes = [];
    client.onTimelineEvent.stream.listen(echoes.add);
    interactor = SendTextMessageInteractor(
      splitter: const MessageSplitter(maxLength: 1000),
      sendQueue: RoomSendQueueService(),
    );
  });

  Event original() => Event(
    type: EventTypes.Message,
    content: {'msgtype': MessageTypes.Text, 'body': 'before', ...custom},
    eventId: r'$original',
    senderId: room.client.userID!,
    originServerTs: DateTime.utc(2026, 12, 8),
    room: room,
  );

  Future<Event> failedEcho(Future<void> Function() send) async {
    server.refuses = true;
    await send();
    await pumpEventQueue();
    server.refuses = false;
    expect(echoes.last.status, EventStatus.error);
    return echoes.last;
  }

  test('a send the server refuses is shown in error, and its retry sends the '
      'same content with the same transaction id', () async {
    final failed = await failedEcho(
      () => interactor.execute(
        room: room,
        text: '**hello** @room',
        inReplyTo: original(),
        extraContent: custom,
      ),
    );

    await _Retrier().retryTextMessage(failed);

    expect(server.sent, hasLength(2));
    expect(server.sent.last.txid, server.sent.first.txid);
    expect(server.sent.last.content, server.sent.first.content);
    expect(server.sent.last.content, containsPair('m.mentions', isNotEmpty));
    expect(
      server.sent.last.content,
      containsPair('app.twake.chat.silent', true),
    );
  });

  test('a refused edit is retried as the same edit, with the keys and a single '
      'edit mark', () async {
    final failed = await failedEcho(
      () =>
          interactor.execute(room: room, text: 'after', editEvent: original()),
    );

    await _Retrier().retryTextMessage(failed);

    expect(server.sent.last.txid, server.sent.first.txid);
    expect(server.sent.last.content, server.sent.first.content);
    expect(server.sent.last.content['body'], '* after');
    expect(server.sent.last.content['m.new_content'], {
      'msgtype': 'm.text',
      'body': 'after',
      ...custom,
    });
  });

  test(
    'a retry the server refuses again is reported and stays retryable',
    () async {
      final failed = await failedEcho(
        () =>
            interactor.execute(room: room, text: 'hello', extraContent: custom),
      );
      server.refuses = true;

      await expectLater(
        _Retrier().retryTextMessage(failed),
        throwsA(isA<StateError>()),
      );

      await pumpEventQueue();
      expect(echoes.last.status, EventStatus.error);
      expect(echoes.last.content, containsPair('app.twake.chat.silent', true));
    },
  );
}
