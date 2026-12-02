import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:mockito/annotations.dart';
import 'package:mockito/mockito.dart';
import 'package:twake_chat/data/room_members/datasources_impl/room_members_datasource_impl.dart';
import 'package:twake_chat/domain/room_members/exceptions/room_members_exception.dart';

import 'room_members_datasource_impl_test.mocks.dart';

@GenerateMocks([Client, Room, User])
void main() {
  const roomId = '!room:example.com';
  const alice = '@alice:example.com';
  const bob = '@bob:example.com';

  late MockClient client;
  late MockRoom room;
  late RoomMembersDatasourceImpl datasource;

  void stubUser(String id, {bool canBan = true}) {
    final user = MockUser();
    when(user.canBan).thenReturn(canBan);
    when(room.unsafeGetUserFromMemoryOrFallback(id)).thenReturn(user);
  }

  setUp(() {
    client = MockClient();
    room = MockRoom();
    when(client.getRoomById(any)).thenReturn(null);
    when(client.getRoomById(roomId)).thenReturn(room);
    when(room.ban(any)).thenAnswer((_) async {});
    when(room.unban(any)).thenAnswer((_) async {});
    when(room.setPower(any, any)).thenAnswer((_) async => r'$event');
    datasource = RoomMembersDatasourceImpl(client);
  });

  group('setPowerLevel', () {
    test('setPowerLevel_whenAllowed_setsTheUserLevel', () async {
      // Act
      await datasource.setPowerLevel(
        roomId: roomId,
        userId: alice,
        powerLevel: 80,
      );

      // Assert
      verify(room.setPower(alice, 80)).called(1);
    });

    test('setPowerLevel_whenForbidden_throwsPermissionDenied', () async {
      // Arrange
      when(room.setPower(any, any)).thenThrow(
        MatrixException.fromJson({'errcode': 'M_FORBIDDEN', 'error': 'no'}),
      );

      // Act & Assert
      await expectLater(
        datasource.setPowerLevel(roomId: roomId, userId: alice, powerLevel: 80),
        throwsA(isA<RoomMembersPermissionDeniedException>()),
      );
    });

    test(
      'setPowerLevel_whenOtherMatrixError_throwsFailedWithMessage',
      () async {
        // Arrange
        when(room.setPower(any, any)).thenThrow(
          MatrixException.fromJson({'errcode': 'M_UNKNOWN', 'error': 'boom'}),
        );

        // Act & Assert
        await expectLater(
          datasource.setPowerLevel(
            roomId: roomId,
            userId: alice,
            powerLevel: 80,
          ),
          throwsA(
            isA<RoomMembersFailedException>().having(
              (e) => e.message,
              'message',
              contains('boom'),
            ),
          ),
        );
      },
    );

    test('setPowerLevel_whenProgrammingError_letsItThrough', () async {
      // Arrange
      when(room.setPower(any, any)).thenThrow(StateError('bug'));

      // Act & Assert
      await expectLater(
        datasource.setPowerLevel(roomId: roomId, userId: alice, powerLevel: 80),
        throwsA(isA<StateError>()),
      );
    });

    test('setPowerLevel_whenRoomUnknown_throwsFailed', () async {
      // Act & Assert
      await expectLater(
        datasource.setPowerLevel(
          roomId: '!other:example.com',
          userId: alice,
          powerLevel: 80,
        ),
        throwsA(isA<RoomMembersFailedException>()),
      );
    });
  });

  group('banMembers', () {
    test('banMembers_always_bansEveryUser', () async {
      // Act
      await datasource.banMembers(roomId: roomId, userIds: [alice, bob]);

      // Assert
      verify(room.ban(alice)).called(1);
      verify(room.ban(bob)).called(1);
      verifyNever(room.setPower(any, any));
    });

    test('banMembers_whenOneFails_bansTheOthersAndReportsIt', () async {
      // Arrange
      when(room.ban(alice)).thenThrow(
        MatrixException.fromJson({'errcode': 'M_FORBIDDEN', 'error': 'no'}),
      );

      // Act & Assert
      await expectLater(
        datasource.banMembers(roomId: roomId, userIds: [alice, bob]),
        throwsA(
          isA<RoomMembersNotBannedException>().having(
            (e) => e.userIds,
            'userIds',
            [alice],
          ),
        ),
      );
      verify(room.ban(bob)).called(1);
    });

    test('banMembers_whenProgrammingError_letsItThrough', () async {
      // Arrange
      when(room.ban(alice)).thenThrow(StateError('bug'));

      // Act & Assert
      await expectLater(
        datasource.banMembers(roomId: roomId, userIds: [alice, bob]),
        throwsA(isA<StateError>()),
      );
    });
  });

  group('removeMember', () {
    void stubPowerLevel(String id, int level, {bool hasState = true}) {
      when(room.getPowerLevelByUserId(id)).thenReturn(PowerLevel(level));
      when(room.getState(EventTypes.RoomPowerLevels)).thenReturn(
        hasState
            ? StrippedStateEvent(
                type: EventTypes.RoomPowerLevels,
                content: {
                  'users': {id: level},
                },
                senderId: bob,
                stateKey: '',
              )
            : null,
      );
    }

    test('removeMember_whenAdmin_demotesToMemberThenBans', () async {
      // Arrange
      stubPowerLevel(alice, 80);

      // Act
      await datasource.removeMember(roomId: roomId, userId: alice);

      // Assert
      verifyInOrder([room.setPower(alice, 10), room.ban(alice)]);
    });

    test('removeMember_whenMember_bansWithoutDemoting', () async {
      // Arrange
      stubPowerLevel(alice, 10);

      // Act
      await datasource.removeMember(roomId: roomId, userId: alice);

      // Assert
      verifyNever(room.setPower(any, any));
      verify(room.ban(alice)).called(1);
    });

    test('removeMember_whenNoPowerLevelsState_bansWithoutDemoting', () async {
      // Arrange
      stubPowerLevel(alice, 80, hasState: false);

      // Act
      await datasource.removeMember(roomId: roomId, userId: alice);

      // Assert
      verifyNever(room.setPower(any, any));
      verify(room.ban(alice)).called(1);
    });

    test('removeMember_whenDemotionFails_stillBans', () async {
      // Arrange
      stubPowerLevel(alice, 80);
      when(room.setPower(any, any)).thenThrow(
        MatrixException.fromJson({'errcode': 'M_FORBIDDEN', 'error': 'no'}),
      );

      // Act
      await datasource.removeMember(roomId: roomId, userId: alice);

      // Assert
      verify(room.ban(alice)).called(1);
    });

    test('removeMember_whenBanForbidden_throwsPermissionDenied', () async {
      // Arrange
      stubPowerLevel(alice, 10);
      when(room.ban(alice)).thenThrow(
        MatrixException.fromJson({'errcode': 'M_FORBIDDEN', 'error': 'no'}),
      );

      // Act & Assert
      await expectLater(
        datasource.removeMember(roomId: roomId, userId: alice),
        throwsA(isA<RoomMembersPermissionDeniedException>()),
      );
    });
  });

  group('canBan', () {
    test('canBan_always_readsTheMemberPermission', () {
      // Arrange
      stubUser(alice);
      stubUser(bob, canBan: false);

      // Act & Assert
      expect(datasource.canBan(roomId: roomId, userId: alice), isTrue);
      expect(datasource.canBan(roomId: roomId, userId: bob), isFalse);
    });
  });

  group('unbanMember', () {
    test('unbanMember_always_unbansTheUser', () async {
      // Act
      await datasource.unbanMember(roomId: roomId, userId: alice);

      // Assert
      verify(room.unban(alice)).called(1);
    });
  });

  test('anyCall_whenNoClient_throwsFailed', () async {
    // Act & Assert
    await expectLater(
      const RoomMembersDatasourceImpl(
        null,
      ).unbanMember(roomId: roomId, userId: alice),
      throwsA(isA<RoomMembersFailedException>()),
    );
  });
}
