import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:matrix/encryption.dart';
import 'package:matrix/matrix.dart';
import 'package:mockito/mockito.dart';
import 'package:twake_chat/data/edit_history/datasources_impl/edit_history_datasource_impl.dart';
import 'package:twake_chat/domain/edit_history/exceptions/edit_history_exception.dart';

import '../../../domain/usecase/room/send_text_message_interactor_test.mocks.dart';

const _roomId = '!room:example.com';
const _eventId = r'$original';
const _decryptedBody = 'decrypted edit';

class _FakeEncryption extends Fake implements Encryption {
  @override
  Future<Event> decryptRoomEvent(
    Event event, {
    bool store = false,
    EventUpdateType updateType = EventUpdateType.timeline,
  }) async => Event(
    type: EventTypes.Message,
    content: _editContent(_decryptedBody),
    eventId: event.eventId,
    senderId: event.senderId,
    originServerTs: event.originServerTs,
    room: event.room,
  );
}

const _editRelation = {
  'rel_type': RelationshipTypes.edit,
  'event_id': _eventId,
};

Map<String, Object?> _editContent(String body) => {
  'msgtype': 'm.text',
  'body': '* $body',
  'm.new_content': {'msgtype': 'm.text', 'body': body},
  'm.relates_to': _editRelation,
};

MatrixEvent _aliceEvent(
  String type,
  Map<String, Object?> content,
  ({String eventId, int minute}) at,
) => MatrixEvent(
  type: type,
  content: content,
  eventId: at.eventId,
  senderId: '@alice:example.com',
  originServerTs: DateTime.utc(2026, 11, 27, 10, at.minute),
);

MatrixEvent _edit(String eventId, String body, int minute) => _aliceEvent(
  EventTypes.Message,
  _editContent(body),
  (eventId: eventId, minute: minute),
);

MatrixEvent _encryptedEdit(String eventId, int minute) => _aliceEvent(
  EventTypes.Encrypted,
  {
    'algorithm': 'm.megolm.v1.aes-sha2',
    'ciphertext': 'AwgA',
    'm.relates_to': _editRelation,
  },
  (eventId: eventId, minute: minute),
);

void main() {
  late MockRoom room;
  late MockClient client;
  late EditHistoryDatasourceImpl datasource;

  PostExpectation<Future<GetRelatingEventsWithRelTypeResponse>> whenEdits() =>
      when(
        client.getRelatingEventsWithRelType(
          _roomId,
          _eventId,
          RelationshipTypes.edit,
          from: anyNamed('from'),
          to: anyNamed('to'),
          limit: anyNamed('limit'),
          dir: anyNamed('dir'),
          recurse: anyNamed('recurse'),
        ),
      );

  void answerWith(List<MatrixEvent> chunk) => whenEdits().thenAnswer(
    (_) async => GetRelatingEventsWithRelTypeResponse(chunk: chunk),
  );

  setUp(() {
    room = MockRoom();
    client = MockClient();
    when(room.id).thenReturn(_roomId);
    when(room.client).thenReturn(client);
    when(room.encrypted).thenReturn(false);
    when(client.getRoomById(_roomId)).thenReturn(room);
    when(client.encryptionEnabled).thenReturn(true);
    when(client.encryption).thenReturn(_FakeEncryption());
    datasource = EditHistoryDatasourceImpl(client);
  });

  test('the edits are read from the m.replace relations of the message, '
      'one page of up to 50, newest first', () async {
    answerWith([]);

    await datasource.getEdits(_roomId, _eventId);

    verify(
      client.getRelatingEventsWithRelType(
        _roomId,
        _eventId,
        RelationshipTypes.edit,
        limit: 50,
        dir: Direction.b,
      ),
    ).called(1);
  });

  test('each edit gives the new text, its time and its sender, not the '
      'starred fallback body', () async {
    answerWith([_edit(r'$e2', 'third', 2), _edit(r'$e1', 'second', 1)]);

    final versions = await datasource.getEdits(_roomId, _eventId);

    expect(versions.map((version) => version.body), ['third', 'second']);
    expect(versions.first.sentAt, DateTime.utc(2026, 11, 27, 10, 2));
    expect(versions.first.senderId, '@alice:example.com');
  });

  test('the edits of an encrypted room come back decrypted', () async {
    when(room.encrypted).thenReturn(true);
    answerWith([_encryptedEdit(r'$e1', 1)]);

    final versions = await datasource.getEdits(_roomId, _eventId);

    expect(versions.single.body, _decryptedBody);
  });

  test('an edit that cannot be decrypted is left out, not shown as '
      'ciphertext', () async {
    when(room.encrypted).thenReturn(true);
    when(client.encryptionEnabled).thenReturn(false);
    answerWith([_encryptedEdit(r'$e2', 2), _edit(r'$e1', 'second', 1)]);

    final versions = await datasource.getEdits(_roomId, _eventId);

    expect(versions.map((version) => version.body), ['second']);
  });

  test('a room the client does not know is a typed error', () async {
    when(client.getRoomById(_roomId)).thenReturn(null);

    await expectLater(
      datasource.getEdits(_roomId, _eventId),
      throwsA(
        isA<EditHistoryRoomNotFoundException>().having(
          (e) => e.roomId,
          'roomId',
          _roomId,
        ),
      ),
    );
  });

  test('with no active account the room is not found', () async {
    await expectLater(
      const EditHistoryDatasourceImpl(null).getEdits(_roomId, _eventId),
      throwsA(
        isA<EditHistoryRoomNotFoundException>().having(
          (e) => e.roomId,
          'roomId',
          _roomId,
        ),
      ),
    );
  });

  group('a server or network failure reaches the caller as an edit history '
      'exception, not an SDK or transport one', () {
    final failures = <String, Exception>{
      'the server answers an error': MatrixException.fromJson({
        'errcode': 'M_UNKNOWN',
        'error': 'boom',
      }),
      'the request times out': TimeoutException('relations'),
      'the connection is lost': http.ClientException('connection lost'),
      'the socket fails': const SocketException('no route to host'),
    };

    failures.forEach((name, failure) {
      test(name, () async {
        whenEdits().thenThrow(failure);

        await expectLater(
          datasource.getEdits(_roomId, _eventId),
          throwsA(
            isA<EditHistoryLoadFailedException>()
                .having((e) => e.roomId, 'roomId', _roomId)
                .having((e) => e.eventId, 'eventId', _eventId),
          ),
        );
      });
    });
  });

  test('a programming error is not hidden behind an edit history '
      'exception', () async {
    whenEdits().thenThrow(StateError('bug'));

    await expectLater(
      datasource.getEdits(_roomId, _eventId),
      throwsA(isA<StateError>()),
    );
  });
}
