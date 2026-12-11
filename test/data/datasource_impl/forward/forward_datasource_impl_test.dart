import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
// ignore: implementation_imports
import 'package:matrix/src/utils/cached_stream_controller.dart';
import 'package:mockito/annotations.dart';
import 'package:mockito/mockito.dart';
import 'package:twake_chat/data/datasource_impl/forward/forward_datasource_impl.dart';
import 'package:twake_chat/domain/forward/exceptions/forward_exception.dart';

import 'forward_datasource_impl_test.mocks.dart';

@GenerateNiceMocks([MockSpec<Client>(), MockSpec<Room>()])
void main() {
  const testRoomId = '!room:example.com';
  const testContent = {'msgtype': 'm.text', 'body': 'hello'};

  late MockClient mockClient;
  late CachedStreamController<Event> timelineEvents;
  late ForwardDatasourceImpl datasource;

  setUp(() {
    mockClient = MockClient();
    timelineEvents = CachedStreamController<Event>();
    when(mockClient.onTimelineEvent).thenReturn(timelineEvents);
    when(mockClient.userID).thenReturn('@me:example.com');
    datasource = ForwardDatasourceImpl(mockClient);
  });

  MockRoom joinedRoom() {
    final mockRoom = MockRoom();
    when(mockRoom.id).thenReturn(testRoomId);
    when(mockRoom.client).thenReturn(mockClient);
    when(mockClient.getRoomById(testRoomId)).thenReturn(mockRoom);
    return mockRoom;
  }

  Event echo(Room room) => Event(
    content: testContent,
    type: EventTypes.Message,
    eventId: 'txid',
    senderId: '@me:example.com',
    originServerTs: DateTime(2026),
    room: room,
    status: EventStatus.sending,
  );

  group('ForwardDatasourceImpl.isJoined', () {
    for (final (name, membership, expected) in [
      ('Joined', Membership.join, true),
      ('Left', Membership.leave, false),
      ('Invited', Membership.invite, false),
    ]) {
      test('isJoined_whenRoomIs${name}_returns$expected', () {
        // Arrange
        final mockRoom = MockRoom();
        when(mockRoom.membership).thenReturn(membership);
        when(mockClient.getRoomById(testRoomId)).thenReturn(mockRoom);

        // Act
        final joined = datasource.isJoined(testRoomId);

        // Assert
        expect(joined, equals(expected));
      });
    }

    test('isJoined_whenRoomIsUnknown_returnsFalse', () {
      // Arrange
      when(mockClient.getRoomById(testRoomId)).thenReturn(null);

      // Act
      final joined = datasource.isJoined(testRoomId);

      // Assert
      expect(joined, isFalse);
    });

    test('isJoined_whenNoClient_returnsFalse', () {
      // Act
      final joined = const ForwardDatasourceImpl(null).isJoined(testRoomId);

      // Assert
      expect(joined, isFalse);
    });
  });

  group('ForwardDatasourceImpl.sendMessage', () {
    test('sendMessage_whenRoomExists_sendsTheContent', () async {
      // Arrange
      final mockRoom = joinedRoom();
      when(mockRoom.sendEvent(testContent)).thenAnswer((_) async => r'$event');

      // Act
      await datasource.sendMessage(roomId: testRoomId, content: testContent);

      // Assert
      verify(mockRoom.sendEvent(testContent)).called(1);
    });

    test('sendMessage_whenRoomIsUnknown_throws', () async {
      // Arrange
      when(mockClient.getRoomById(testRoomId)).thenReturn(null);

      // Act & Assert
      await expectLater(
        datasource.sendMessage(roomId: testRoomId, content: testContent),
        throwsA(isA<ForwardRoomNotFoundException>()),
      );
    });

    test('sendMessage_whenSendFails_rethrows', () async {
      // Arrange
      final mockRoom = joinedRoom();
      when(mockRoom.sendEvent(testContent)).thenThrow(Exception('network'));

      // Act & Assert
      await expectLater(
        datasource.sendMessage(roomId: testRoomId, content: testContent),
        throwsException,
      );
    });

    test('sendMessage_whenTheSendHasABug_doesNotLogItAsAFailure', () async {
      // Arrange
      final mockRoom = joinedRoom();
      when(mockRoom.sendEvent(testContent)).thenThrow(StateError('bug'));
      Logs().outputEvents.clear();

      // Act & Assert
      await expectLater(
        datasource.sendMessage(roomId: testRoomId, content: testContent),
        throwsStateError,
      );
      expect(Logs().outputEvents, isEmpty);
    });

    for (final (name, Future<String?> Function() done, level) in [
      ('Refused', () async => null, Level.warning),
      ('Throws', () async => throw Exception('network'), Level.error),
    ]) {
      test('sendMessage_whenTheSendIs${name}Later_logsIt', () async {
        // Arrange
        final mockRoom = joinedRoom();
        when(mockRoom.sendEvent(testContent)).thenAnswer((_) {
          timelineEvents.add(echo(mockRoom));
          return done();
        });
        Logs().outputEvents.clear();

        // Act
        await datasource.sendMessage(roomId: testRoomId, content: testContent);
        await pumpEventQueue();

        // Assert
        expect(
          Logs().outputEvents.map((event) => (event.level, event.title)),
          contains((
            level,
            'ForwardDatasourceImpl::sendMessage(): not sent in $testRoomId',
          )),
        );
      });
    }

    test(
      'sendMessage_whileTheServerCannotBeReached_completesOnceShown',
      () async {
        // Arrange
        final mockRoom = joinedRoom();
        when(mockRoom.sendEvent(testContent)).thenAnswer((_) {
          timelineEvents.add(echo(mockRoom));
          return Completer<String?>().future;
        });

        // Act & Assert
        await datasource
            .sendMessage(roomId: testRoomId, content: testContent)
            .timeout(const Duration(seconds: 1));
      },
    );
  });
}
