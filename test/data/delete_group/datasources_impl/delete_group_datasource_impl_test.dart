import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:matrix/matrix.dart';
import 'package:matrix/src/utils/cached_stream_controller.dart';
import 'package:mockito/annotations.dart';
import 'package:mockito/mockito.dart';
import 'package:twake_chat/data/delete_group/datasources_impl/delete_group_datasource_impl.dart';
import 'package:twake_chat/domain/delete_group/exceptions/delete_group_exception.dart';

import 'delete_group_datasource_impl_test.mocks.dart';

@GenerateMocks([Client, Room, User])
void main() {
  const roomId = '!room:example.com';
  const alice = '@alice:example.com';
  const bob = '@bob:example.com';
  const charlie = '@charlie:example.com';

  late MockClient client;
  late MockRoom room;
  late DeleteGroupDatasourceImpl datasource;

  void stubLevels(
    Map<String, int> users, {
    Set<String> creators = const {},
    int usersDefault = 0,
  }) {
    when(room.getState(EventTypes.RoomPowerLevels)).thenReturn(
      StrippedStateEvent(
        type: EventTypes.RoomPowerLevels,
        content: {'users': users, 'users_default': usersDefault},
        senderId: alice,
        stateKey: '',
      ),
    );
    when(room.creatorUserIds).thenReturn(creators);
    when(room.getPowerLevelByUserId(any)).thenAnswer(
      (invocation) => creators.contains(invocation.positionalArguments.first)
          ? PowerLevel.owner
          : PowerLevel(
              users[invocation.positionalArguments.first] ?? usersDefault,
            ),
    );
    when(room.ownPowerLevel).thenReturn(
      creators.contains(alice)
          ? PowerLevel.owner
          : PowerLevel(users[alice] ?? 0),
    );
  }

  void stubMembership(String userId, String? membership) {
    when(room.getState(EventTypes.RoomMember, userId)).thenReturn(
      membership == null
          ? null
          : StrippedStateEvent(
              type: EventTypes.RoomMember,
              content: {'membership': membership},
              senderId: userId,
              stateKey: userId,
            ),
    );
  }

  User member(String id) {
    final user = MockUser();
    when(user.id).thenReturn(id);
    return user;
  }

  setUp(() {
    client = MockClient();
    room = MockRoom();
    when(client.userID).thenReturn(alice);
    when(client.getRoomById(any)).thenReturn(null);
    when(client.getRoomById(roomId)).thenReturn(room);
    when(room.client).thenReturn(client);
    when(room.isDirectChat).thenReturn(false);
    when(room.isSpace).thenReturn(false);
    when(room.canKick).thenReturn(true);
    when(room.getState(EventTypes.RoomMember, any)).thenReturn(null);
    stubLevels({alice: 100, bob: 50});
    stubMembership(bob, 'join');
    datasource = DeleteGroupDatasourceImpl(client);
  });

  group('canDelete', () {
    test('canDelete_whenOwnerOutranksEveryone_isTrue', () {
      // Act & Assert
      expect(datasource.canDelete(roomId), isTrue);
    });

    test('canDelete_whenCreatorOfAV12Room_isTrue', () {
      // Arrange
      stubLevels({bob: 100}, creators: {alice});

      // Act & Assert
      expect(datasource.canDelete(roomId), isTrue);
    });

    test('canDelete_whenBelowOwner_isFalse', () {
      // Arrange
      stubLevels({alice: 80});

      // Act & Assert
      expect(datasource.canDelete(roomId), isFalse);
    });

    test('canDelete_whenAnotherMemberHasTheSameLevel_isFalse', () {
      // Arrange
      stubLevels({alice: 100, charlie: 100});
      stubMembership(charlie, 'invite');

      // Act & Assert
      expect(datasource.canDelete(roomId), isFalse);
    });

    test('canDelete_whenTheEqualHasLeft_isTrue', () {
      // Arrange
      stubLevels({alice: 100, charlie: 100});
      stubMembership(charlie, 'leave');

      // Act & Assert
      expect(datasource.canDelete(roomId), isTrue);
    });

    test('canDelete_whenTheEqualMembershipIsUnknown_isFalse', () {
      // Arrange
      stubLevels({alice: 100, charlie: 100});

      // Act & Assert
      expect(datasource.canDelete(roomId), isFalse);
    });

    test('canDelete_whenTheDefaultLevelMatchesMine_isFalse', () {
      // Arrange
      stubLevels({alice: 100}, usersDefault: 100);

      // Act & Assert
      expect(datasource.canDelete(roomId), isFalse);
    });

    test('canDelete_whenCreatorAndDefaultLevelIsHigh_isTrue', () {
      // Arrange
      stubLevels({}, creators: {alice}, usersDefault: 100);

      // Act & Assert
      expect(datasource.canDelete(roomId), isTrue);
    });

    test('canDelete_whenDirectChat_isFalse', () {
      // Arrange
      when(room.isDirectChat).thenReturn(true);

      // Act & Assert
      expect(datasource.canDelete(roomId), isFalse);
    });

    test('canDelete_whenSpace_isFalse', () {
      // Arrange
      when(room.isSpace).thenReturn(true);

      // Act & Assert
      expect(datasource.canDelete(roomId), isFalse);
    });

    test('canDelete_whenKickIsNotAllowed_isFalse', () {
      // Arrange
      when(room.canKick).thenReturn(false);

      // Act & Assert
      expect(datasource.canDelete(roomId), isFalse);
    });

    test('canDelete_whenRoomIsUnknown_isFalse', () {
      // Act & Assert
      expect(datasource.canDelete('!other:example.com'), isFalse);
    });
  });

  group('watchCanDelete', () {
    test('watchCanDelete_whenRoomIsUnknown_emitsFalseAndCloses', () {
      // Act
      final result = datasource.watchCanDelete('!other:example.com');

      // Assert
      expect(result, emitsInOrder([false, emitsDone]));
    });

    test('watchCanDelete_onRoomUpdates_emitsOnlyChanges', () async {
      // Arrange
      final updates = CachedStreamController<String>();
      when(room.onUpdate).thenReturn(updates);
      final result = datasource.watchCanDelete(roomId);
      final expectation = expectLater(
        result,
        emitsInOrder([true, false, emitsDone]),
      );
      await pumpEventQueue();

      // Act
      updates.add(roomId);
      await pumpEventQueue();
      stubLevels({alice: 100, bob: 100});
      updates.add(roomId);
      await pumpEventQueue();
      updates.add(roomId);
      await updates.close();

      // Assert
      await expectation;
    });
  });

  group('close', () {
    setUp(() {
      when(room.setJoinRules(any)).thenAnswer((_) async {});
      when(
        client.setRoomVisibilityOnDirectory(
          any,
          visibility: anyNamed('visibility'),
        ),
      ).thenAnswer((_) async {});
    });

    test('close_whenPublic_makesItInviteOnlyAndUnlisted', () async {
      // Arrange
      when(room.joinRules).thenReturn(JoinRules.public);

      // Act
      await datasource.close(roomId);

      // Assert
      verify(room.setJoinRules(JoinRules.invite)).called(1);
      verify(
        client.setRoomVisibilityOnDirectory(
          roomId,
          visibility: Visibility.private,
        ),
      ).called(1);
    });

    test('close_whenRateLimited_retriesTheJoinRule', () async {
      // Arrange
      when(room.joinRules).thenReturn(JoinRules.public);
      var calls = 0;
      when(room.setJoinRules(any)).thenAnswer((_) async {
        if (calls++ == 0) {
          throw MatrixException(
            http.Response(
              '{"errcode":"M_LIMIT_EXCEEDED","error":"slow down"}',
              429,
              headers: {'retry-after': '0'},
            ),
          );
        }
      });

      // Act
      await datasource.close(roomId);

      // Assert
      verify(room.setJoinRules(JoinRules.invite)).called(2);
    });

    test('close_whenAlreadyInviteOnly_keepsTheRule', () async {
      // Arrange
      when(room.joinRules).thenReturn(JoinRules.invite);

      // Act
      await datasource.close(roomId);

      // Assert
      verifyNever(room.setJoinRules(any));
    });

    test('close_whenUnlistingFails_throwsPermissionDenied', () async {
      // Arrange
      when(room.joinRules).thenReturn(JoinRules.invite);
      when(
        client.setRoomVisibilityOnDirectory(
          any,
          visibility: anyNamed('visibility'),
        ),
      ).thenThrow(
        MatrixException.fromJson({'errcode': 'M_FORBIDDEN', 'error': 'no'}),
      );

      // Act & Assert
      await expectLater(
        datasource.close(roomId),
        throwsA(isA<DeleteGroupPermissionDeniedException>()),
      );
    });

    test('close_whenTheRuleIsRefused_throwsPermissionDenied', () async {
      // Arrange
      when(room.joinRules).thenReturn(JoinRules.public);
      when(room.setJoinRules(any)).thenThrow(
        MatrixException.fromJson({'errcode': 'M_FORBIDDEN', 'error': 'no'}),
      );

      // Act & Assert
      await expectLater(
        datasource.close(roomId),
        throwsA(isA<DeleteGroupPermissionDeniedException>()),
      );
    });
  });

  test('fetchOtherMemberIds_listsJoinedAndInvitedButNotMe', () async {
    // Arrange
    when(
      room.requestParticipants(
        [Membership.join, Membership.invite],
        false,
        null,
        true,
      ),
    ).thenAnswer((_) async => [member(alice), member(bob), member(charlie)]);

    // Act
    final ids = await datasource.fetchOtherMemberIds(roomId);

    // Assert
    expect(ids, [bob, charlie]);
  });

  group('kick', () {
    test('kick_whenAllowed_kicksTheUser', () async {
      // Arrange
      when(room.kick(any)).thenAnswer((_) async {});

      // Act
      await datasource.kick(roomId: roomId, userId: bob);

      // Assert
      verify(room.kick(bob)).called(1);
    });

    test('kick_whenRateLimited_retriesOnceAfterTheWait', () async {
      // Arrange
      var calls = 0;
      when(room.kick(any)).thenAnswer((_) async {
        if (calls++ == 0) {
          throw MatrixException.fromJson({
            'errcode': 'M_LIMIT_EXCEEDED',
            'error': 'slow down',
            'retry_after_ms': 1,
          });
        }
      });

      // Act
      await datasource.kick(roomId: roomId, userId: bob);

      // Assert
      verify(room.kick(bob)).called(2);
    });

    test('kick_whenStillRateLimited_throwsFailed', () async {
      // Arrange
      when(room.kick(any)).thenThrow(
        MatrixException.fromJson({
          'errcode': 'M_LIMIT_EXCEEDED',
          'error': 'slow down',
          'retry_after_ms': 1,
        }),
      );

      // Act & Assert
      await expectLater(
        datasource.kick(roomId: roomId, userId: bob),
        throwsA(isA<DeleteGroupFailedException>()),
      );
      verify(room.kick(bob)).called(2);
    });

    test('kick_whenRateLimitedWithOnlyTheHeader_retriesAfterTheWait', () async {
      // Arrange
      var calls = 0;
      when(room.kick(any)).thenAnswer((_) async {
        if (calls++ == 0) {
          throw MatrixException(
            http.Response(
              '{"errcode":"M_LIMIT_EXCEEDED","error":"slow down"}',
              429,
              headers: {'retry-after': '0'},
            ),
          );
        }
      });

      // Act
      await datasource.kick(roomId: roomId, userId: bob);

      // Assert
      verify(room.kick(bob)).called(2);
    });

    test('kick_whenTheHeaderAsksTooLongAWait_throwsWithoutRetrying', () async {
      // Arrange
      when(room.kick(any)).thenThrow(
        MatrixException(
          http.Response(
            '{"errcode":"M_LIMIT_EXCEEDED","error":"slow down","retry_after_ms":1}',
            429,
            headers: {'retry-after': '60'},
          ),
        ),
      );

      // Act & Assert
      await expectLater(
        datasource.kick(roomId: roomId, userId: bob),
        throwsA(isA<DeleteGroupFailedException>()),
      );
      verify(room.kick(bob)).called(1);
    });

    test('kick_whenOtherMatrixError_throwsFailed', () async {
      // Arrange
      when(room.kick(any)).thenThrow(
        MatrixException.fromJson({'errcode': 'M_UNKNOWN', 'error': 'boom'}),
      );

      // Act & Assert
      await expectLater(
        datasource.kick(roomId: roomId, userId: bob),
        throwsA(isA<DeleteGroupFailedException>()),
      );
    });
  });

  group('leaveAndForget', () {
    test('leaveAndForget_leavesThenForgets', () async {
      // Arrange
      when(room.leave()).thenAnswer((_) async {});
      when(room.forget()).thenAnswer((_) async {});

      // Act
      await datasource.leaveAndForget(roomId);

      // Assert
      verifyInOrder([room.leave(), room.forget()]);
    });

    test('leaveAndForget_whenRateLimited_retriesThenForgets', () async {
      // Arrange
      var calls = 0;
      when(room.leave()).thenAnswer((_) async {
        if (calls++ == 0) {
          throw MatrixException(
            http.Response(
              '{"errcode":"M_LIMIT_EXCEEDED","error":"slow down"}',
              429,
              headers: {'retry-after': '0'},
            ),
          );
        }
      });
      when(room.forget()).thenAnswer((_) async {});

      // Act
      await datasource.leaveAndForget(roomId);

      // Assert
      verify(room.leave()).called(2);
      verify(room.forget()).called(1);
    });

    test('leaveAndForget_whenForgettingFails_stillSucceeds', () async {
      // Arrange
      when(room.leave()).thenAnswer((_) async {});
      when(room.forget()).thenThrow(Exception('offline'));

      // Act & Assert
      await expectLater(datasource.leaveAndForget(roomId), completes);
    });

    test('leaveAndForget_whenLeavingFails_neverForgets', () async {
      // Arrange
      when(room.leave()).thenThrow(Exception('offline'));

      // Act & Assert
      await expectLater(
        datasource.leaveAndForget(roomId),
        throwsA(isA<DeleteGroupFailedException>()),
      );
      verifyNever(room.forget());
    });
  });
}
