import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mockito/annotations.dart';
import 'package:mockito/mockito.dart';
import 'package:twake_chat/data/room_members/repositories/room_members_repository_impl.provider.dart';
import 'package:twake_chat/domain/room_members/exceptions/room_members_exception.dart';
import 'package:twake_chat/domain/room_members/repositories/room_members_repository.dart';
import 'package:twake_chat/pages/profile_info/profile_info_body/transfer_ownership_controller.dart';
import 'package:twake_chat/pages/profile_info/profile_info_body/transfer_ownership_state.dart';

import '../../chat_details/fake_room_members_repository.dart';
import 'transfer_ownership_controller_test.mocks.dart';

@GenerateNiceMocks([MockSpec<RoomMembersRepository>()])
void main() {
  const roomId = '!room:example.com';
  const alice = '@alice:example.com';

  late MockRoomMembersRepository mockRepository;
  late ProviderContainer container;
  late List<TransferOwnershipState> states;

  ProviderContainer createContainer(RoomMembersRepository repository) {
    final container = ProviderContainer.test(
      retry: (_, _) => null,
      overrides: [roomMembersRepositoryProvider.overrideWithValue(repository)],
    );
    states = [];
    container.listen(
      transferOwnershipControllerProvider(roomId),
      (_, next) => states.add(next),
      fireImmediately: true,
    );
    return container;
  }

  TransferOwnershipController controller() =>
      container.read(transferOwnershipControllerProvider(roomId).notifier);

  setUp(() {
    mockRepository = MockRoomMembersRepository();
    container = createContainer(mockRepository);
  });

  test('transfer_whenSaved_emitsBusyThenDone', () async {
    // Act
    await controller().transfer(alice);

    // Assert
    expect(states, const [
      TransferOwnershipState.idle(),
      TransferOwnershipState.busy(),
      TransferOwnershipState.done(),
    ]);
    verify(
      mockRepository.transferOwnership(roomId: roomId, userId: alice),
    ).called(1);
  });

  test('transfer_whenForbidden_emitsFailedWithPermissionDenied', () async {
    // Arrange
    when(
      mockRepository.transferOwnership(roomId: roomId, userId: alice),
    ).thenThrow(const RoomMembersPermissionDeniedException());

    // Act
    await controller().transfer(alice);

    // Assert
    expect(
      states.last,
      const TransferOwnershipState.failed(
        RoomMembersPermissionDeniedException(),
      ),
    );
  });

  test('transfer_whenUnexpectedError_emitsFailedAndRethrows', () async {
    // Arrange
    when(
      mockRepository.transferOwnership(roomId: roomId, userId: alice),
    ).thenThrow(StateError('boom'));

    // Act & Assert
    await expectLater(controller().transfer(alice), throwsStateError);
    expect(
      states.last,
      isA<TransferOwnershipFailed>().having(
        (state) => state.error,
        'error',
        isA<RoomMembersFailedException>(),
      ),
    );
  });

  test('transfer_whenBusy_ignoresTheSecondCall', () async {
    // Arrange
    final fake = FakeRoomMembersRepository();
    container = createContainer(fake);

    // Act
    final first = controller().transfer(alice);
    await controller().transfer(alice);
    fake.pending.complete();
    await first;

    // Assert
    expect(states, const [
      TransferOwnershipState.idle(),
      TransferOwnershipState.busy(),
      TransferOwnershipState.done(),
    ]);
  });

  test(
    'transfer_whenDisposedWhilePending_completesWithoutTouchingState',
    () async {
      // Arrange
      container = ProviderContainer.test(
        retry: (_, _) => null,
        overrides: [
          roomMembersRepositoryProvider.overrideWithValue(
            FakeRoomMembersRepository(),
          ),
        ],
      );
      final fake =
          container.read(roomMembersRepositoryProvider)
              as FakeRoomMembersRepository;
      final subscription = container.listen(
        transferOwnershipControllerProvider(roomId),
        (_, _) {},
      );
      final transfer = controller().transfer(alice);

      // Act
      subscription.close();
      await container.pump();
      fake.pending.complete();

      // Assert
      expect(
        container.exists(transferOwnershipControllerProvider(roomId)),
        isFalse,
      );
      await expectLater(transfer, completes);
    },
  );
}
