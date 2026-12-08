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

  group('transferOwnership', () {
    void stubPowerLevels(Map<String, Object?>? content) {
      when(room.client).thenReturn(client);
      when(client.userID).thenReturn(bob);
      when(room.ownPowerLevel).thenReturn(PowerLevel(100));
      when(room.getState(EventTypes.RoomPowerLevels)).thenReturn(
        content == null
            ? null
            : StrippedStateEvent(
                type: EventTypes.RoomPowerLevels,
                content: content,
                senderId: bob,
                stateKey: '',
              ),
      );
      when(
        client.setRoomStateWithKey(any, any, any, any),
      ).thenAnswer((_) async => r'$event');
    }

    test(
      'transferOwnership_always_swapsLevelsInOneEventAndKeepsTheRest',
      () async {
        // Arrange
        stubPowerLevels({
          'users_default': 10,
          'ban': 50,
          'users': {bob: 100, '@carol:example.com': 50},
        });

        // Act
        await datasource.transferOwnership(roomId: roomId, userId: alice);

        // Assert
        verify(
          client.setRoomStateWithKey(roomId, EventTypes.RoomPowerLevels, '', {
            'users_default': 10,
            'ban': 50,
            'users': {bob: 10, '@carol:example.com': 50, alice: 100},
          }),
        ).called(1);
      },
    );

    test('transferOwnership_whenNoPowerLevels_throwsWithoutWriting', () async {
      // Arrange
      stubPowerLevels(null);

      // Act & Assert
      await expectLater(
        datasource.transferOwnership(roomId: roomId, userId: alice),
        throwsA(isA<RoomMembersFailedException>()),
      );
      verifyNever(client.setRoomStateWithKey(any, any, any, any));
    });

    test('transferOwnership_toOneself_throwsWithoutWriting', () async {
      // Arrange
      stubPowerLevels({
        'users': {bob: 100},
      });

      // Act & Assert
      await expectLater(
        datasource.transferOwnership(roomId: roomId, userId: bob),
        throwsA(isA<RoomMembersFailedException>()),
      );
      verifyNever(client.setRoomStateWithKey(any, any, any, any));
    });

    test(
      'transferOwnership_whenUsersIsMalformed_throwsWithoutWriting',
      () async {
        // Arrange
        stubPowerLevels({'users': 'not a map'});

        // Act & Assert
        await expectLater(
          datasource.transferOwnership(roomId: roomId, userId: alice),
          throwsA(isA<RoomMembersFailedException>()),
        );
        verifyNever(client.setRoomStateWithKey(any, any, any, any));
      },
    );

    test('transferOwnership_whenForbidden_throwsPermissionDenied', () async {
      // Arrange
      stubPowerLevels({
        'users': {bob: 100},
      });
      when(client.setRoomStateWithKey(any, any, any, any)).thenThrow(
        MatrixException.fromJson({'errcode': 'M_FORBIDDEN', 'error': 'no'}),
      );

      // Act & Assert
      await expectLater(
        datasource.transferOwnership(roomId: roomId, userId: alice),
        throwsA(isA<RoomMembersPermissionDeniedException>()),
      );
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
