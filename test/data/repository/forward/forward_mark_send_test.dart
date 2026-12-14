// ignore_for_file: depend_on_referenced_packages

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/encryption/utils/outbound_group_session.dart';
import 'package:matrix/encryption/utils/stored_inbound_group_session.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/data/datasource_impl/forward/forward_datasource_impl.dart';
import 'package:twake_chat/data/repository/forward/forward_repository_impl.dart';
import 'package:twake_chat/domain/forward/usecases/forward_messages_usecase.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/forwarded_event_extension.dart';

import '../../../fake_client.dart';
import '../../../lenient_database.dart';

const _roomId = '!1234:fakeServer.notExisting';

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

void main() {
  late Room room;
  late ForwardMessagesUseCase useCase;

  setUp(() async {
    final client = await getClient(database: _EncryptingDatabase());
    room = Room(client: client, id: _roomId, membership: Membership.join);
    client.rooms.add(room);
    useCase = ForwardMessagesUseCase(
      ForwardRepositoryImpl(ForwardDatasourceImpl(client)),
    );
    FakeMatrixApi.calledEndpoints.clear();
  });

  // A forward completes once shown: the server gets it afterwards.
  Future<void> forward() async {
    final Future<Event> sent = room.client.onTimelineEvent.stream.firstWhere(
      (event) => event.roomId == _roomId && event.status.isSent,
    );
    await useCase.execute(
      messages: [
        {'msgtype': MessageTypes.Text, 'body': 'secret'},
      ],
      roomIds: [_roomId],
    );
    await sent;
  }

  Event received(String type, Map<String, Object?> content) => Event(
    type: type,
    content: content,
    eventId: r'$wire',
    senderId: room.client.userID!,
    originServerTs: DateTime.utc(2026, 12, 8),
    room: room,
  );

  test('in a clear room the copy sent is read as a forward', () async {
    await forward();

    final sent = _sentContents('m.room.message').single;
    expect(received(EventTypes.Message, sent).isForwarded, isTrue);
  });

  test(
    'in an encrypted room the mark is inside the encrypted payload',
    () async {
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

      await forward();

      expect(_sentContents('m.room.message'), isEmpty);
      final wire = _sentContents('m.room.encrypted').single;
      final encrypted = received(EventTypes.Encrypted, wire);
      expect(encrypted.isForwarded, isFalse);
      expect(
        room.client.encryption!.decryptRoomEventSync(encrypted).isForwarded,
        isTrue,
      );
    },
  );
}
