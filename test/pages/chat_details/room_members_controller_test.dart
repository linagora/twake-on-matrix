import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mockito/annotations.dart';
import 'package:mockito/mockito.dart';
import 'package:twake_chat/data/room_members/repositories/room_members_repository_impl.provider.dart';
import 'package:twake_chat/domain/room_members/exceptions/room_members_exception.dart';
import 'package:twake_chat/domain/room_members/repositories/room_members_repository.dart';
import 'package:twake_chat/pages/chat_details/room_members_controller.dart';
import 'package:twake_chat/pages/chat_details/room_members_state.dart';

import 'room_members_controller_test.mocks.dart';

@GenerateNiceMocks([MockSpec<RoomMembersRepository>()])
void main() {
  const roomId = '!room:example.com';
  const alice = '@alice:example.com';
  const bob = '@bob:example.com';

  late MockRoomMembersRepository mockRepository;
  late ProviderContainer container;
  late ProviderSubscription<RoomMembersState> subscription;

  setUp(() {
    mockRepository = MockRoomMembersRepository();
    when(
      mockRepository.canBan(
        roomId: anyNamed('roomId'),
        userId: anyNamed('userId'),
      ),
    ).thenReturn(true);
    container = ProviderContainer.test(
      retry: (_, _) => null,
      overrides: [
        roomMembersRepositoryProvider.overrideWithValue(mockRepository),
      ],
    );
    subscription = container.listen(
      roomMembersControllerProvider(roomId),
      (_, _) {},
    );
  });

  tearDown(() => subscription.close());

  RoomMembersController controller() =>
      container.read(roomMembersControllerProvider(roomId).notifier);

  RoomMembersState state() =>
      container.read(roomMembersControllerProvider(roomId));

  void denyBan(String userId) => when(
    mockRepository.canBan(roomId: roomId, userId: userId),
  ).thenReturn(false);

  void expectNotBanned(List<String> userIds) => expect(
    state(),
    isA<RoomMembersFailed>()
        .having((s) => s.action, 'action', RoomMembersAction.remove)
        .having(
          (s) => s.error,
          'error',
          isA<RoomMembersNotBannedException>().having(
            (e) => e.userIds,
            'userIds',
            userIds,
          ),
        ),
  );

  test('build_always_startsIdle', () {
    // Act
    final initial = state();

    // Assert
    expect(initial, const RoomMembersState.idle());
  });

  test('changeRole_whenSaved_emitsBusyThenDone', () async {
    // Arrange
    final completer = Completer<void>();
    when(
      mockRepository.setPowerLevel(
        roomId: roomId,
        userId: alice,
        powerLevel: 80,
      ),
    ).thenAnswer((_) => completer.future);

    // Act
    final future = controller().changeRole(userId: alice, powerLevel: 80);
    final whileBusy = state();
    completer.complete();
    await future;

    // Assert
    expect(
      whileBusy,
      const RoomMembersState.busy(RoomMembersAction.changeRole),
    );
    expect(state(), const RoomMembersState.done(RoomMembersAction.changeRole));
  });

  test('changeRole_whenForbidden_emitsFailedWithPermissionDenied', () async {
    // Arrange
    const error = RoomMembersPermissionDeniedException();
    when(
      mockRepository.setPowerLevel(
        roomId: anyNamed('roomId'),
        userId: anyNamed('userId'),
        powerLevel: anyNamed('powerLevel'),
      ),
    ).thenThrow(error);

    // Act
    await controller().changeRole(userId: alice, powerLevel: 80);

    // Assert
    expect(
      state(),
      const RoomMembersState.failed(RoomMembersAction.changeRole, error),
    );
  });

  test('removeMembers_whenRemoved_bansEveryUserAndEmitsDone', () async {
    // Act
    await controller().removeMembers([alice, bob]);

    // Assert
    verify(
      mockRepository.banMembers(roomId: roomId, userIds: [alice, bob]),
    ).called(1);
    expect(state(), const RoomMembersState.done(RoomMembersAction.remove));
  });

  final withoutServerCall = [
    (
      name: 'removeMembers_whenNoUser_staysIdle',
      denied: <String>[],
      act: (RoomMembersController c) => c.removeMembers([]),
      expected: const RoomMembersState.idle(),
    ),
    (
      name: 'removeMembers_whenNoneAllowed_bansNobody',
      denied: [alice, bob],
      act: (RoomMembersController c) => c.removeMembers([alice, bob]),
      expected: const RoomMembersState.failed(
        RoomMembersAction.remove,
        RoomMembersPermissionDeniedException(),
      ),
    ),
    (
      name: 'unban_whenNotAllowed_emitsFailedWithoutCallingTheServer',
      denied: [alice],
      act: (RoomMembersController c) => c.unban(alice),
      expected: const RoomMembersState.failed(
        RoomMembersAction.unban,
        RoomMembersPermissionDeniedException(),
      ),
    ),
  ];

  for (final scenario in withoutServerCall) {
    test(scenario.name, () async {
      // Arrange
      scenario.denied.forEach(denyBan);

      // Act
      await scenario.act(controller());

      // Assert
      expect(state(), scenario.expected);
      verifyNever(
        mockRepository.banMembers(
          roomId: anyNamed('roomId'),
          userIds: anyNamed('userIds'),
        ),
      );
      verifyNever(
        mockRepository.unbanMember(
          roomId: anyNamed('roomId'),
          userId: anyNamed('userId'),
        ),
      );
    });
  }

  test('removeMembers_whenOneNotAllowed_bansTheOthers', () async {
    // Arrange
    denyBan(bob);

    // Act
    await controller().removeMembers([alice, bob]);

    // Assert
    verify(mockRepository.banMembers(roomId: roomId, userIds: [alice]));
    expectNotBanned([bob]);
  });

  test('removeMembers_whenSomeFail_reportsThemWithTheNotAllowed', () async {
    // Arrange
    const carol = '@carol:example.com';
    denyBan(bob);
    when(
      mockRepository.banMembers(roomId: roomId, userIds: [alice, carol]),
    ).thenThrow(const RoomMembersNotBannedException([carol]));

    // Act
    await controller().removeMembers([alice, bob, carol]);

    // Assert
    expectNotBanned([bob, carol]);
  });

  test('removeMember_whenRemoved_emitsBusyThenDone', () async {
    // Arrange
    final completer = Completer<void>();
    when(
      mockRepository.removeMember(roomId: roomId, userId: alice),
    ).thenAnswer((_) => completer.future);

    // Act
    final future = controller().removeMember(alice);
    final whileBusy = state();
    completer.complete();
    await future;

    // Assert
    expect(
      whileBusy,
      const RoomMembersState.busy(RoomMembersAction.removeMember),
    );
    expect(
      state(),
      const RoomMembersState.done(RoomMembersAction.removeMember),
    );
  });

  test(
    'removeMember_whenNotAllowed_emitsFailedWithoutCallingTheServer',
    () async {
      // Arrange
      when(
        mockRepository.canBan(roomId: roomId, userId: alice),
      ).thenReturn(false);

      // Act
      await controller().removeMember(alice);

      // Assert
      expect(
        state(),
        const RoomMembersState.failed(
          RoomMembersAction.removeMember,
          RoomMembersPermissionDeniedException(),
        ),
      );
      verifyNever(
        mockRepository.removeMember(
          roomId: anyNamed('roomId'),
          userId: anyNamed('userId'),
        ),
      );
    },
  );

  test('removeMember_whenFailed_emitsFailedWithTheMessage', () async {
    // Arrange
    const error = RoomMembersFailedException('M_UNKNOWN: boom');
    when(
      mockRepository.removeMember(roomId: roomId, userId: alice),
    ).thenThrow(error);

    // Act
    await controller().removeMember(alice);

    // Assert
    expect(
      state(),
      const RoomMembersState.failed(RoomMembersAction.removeMember, error),
    );
  });

  test('unban_whenFailed_emitsFailedWithTheMessage', () async {
    // Arrange
    const error = RoomMembersFailedException('M_UNKNOWN: boom');
    when(
      mockRepository.unbanMember(roomId: roomId, userId: alice),
    ).thenThrow(error);

    // Act
    await controller().unban(alice);

    // Assert
    expect(
      state(),
      const RoomMembersState.failed(RoomMembersAction.unban, error),
    );
  });

  test('unban_whileBusy_ignoresTheSecondCall', () async {
    // Arrange
    final completer = Completer<void>();
    when(
      mockRepository.unbanMember(
        roomId: anyNamed('roomId'),
        userId: anyNamed('userId'),
      ),
    ).thenAnswer((_) => completer.future);

    // Act
    final first = controller().unban(alice);
    await controller().unban(bob);
    completer.complete();
    await first;

    // Assert
    verify(mockRepository.unbanMember(roomId: roomId, userId: alice)).called(1);
    verifyNever(mockRepository.unbanMember(roomId: roomId, userId: bob));
  });

  test('unban_whenUnexpectedError_emitsFailedAndRethrows', () async {
    // Arrange
    when(
      mockRepository.unbanMember(
        roomId: anyNamed('roomId'),
        userId: anyNamed('userId'),
      ),
    ).thenThrow(StateError('No active Matrix client'));

    // Act
    await expectLater(controller().unban(alice), throwsStateError);

    // Assert
    expect(
      state(),
      isA<RoomMembersFailed>()
          .having((s) => s.action, 'action', RoomMembersAction.unban)
          .having((s) => s.error, 'error', isA<RoomMembersFailedException>()),
    );
  });
}
