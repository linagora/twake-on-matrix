import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mockito/annotations.dart';
import 'package:mockito/mockito.dart';
import 'package:twake_chat/data/delete_group/repositories/delete_group_repository_impl.provider.dart';
import 'package:twake_chat/domain/delete_group/exceptions/delete_group_exception.dart';
import 'package:twake_chat/domain/delete_group/repositories/delete_group_repository.dart';
import 'package:twake_chat/pages/chat_details/delete_group/delete_group_controller.dart';

import 'delete_group_controller_test.mocks.dart';

@GenerateNiceMocks([MockSpec<DeleteGroupRepository>()])
void main() {
  const roomId = '!room:example.com';

  late MockDeleteGroupRepository repository;

  ProviderContainer createContainer({Stream<bool>? canDelete}) {
    when(
      repository.watchCanDelete(roomId),
    ).thenAnswer((_) => canDelete ?? Stream.value(true));
    final container = ProviderContainer.test(
      retry: (_, _) => null,
      overrides: [deleteGroupRepositoryProvider.overrideWithValue(repository)],
    );
    container.listen(deleteGroupControllerProvider(roomId), (_, _) {});
    return container;
  }

  setUp(() {
    repository = MockDeleteGroupRepository();
    when(repository.canDelete(roomId)).thenReturn(true);
    when(repository.fetchOtherMemberIds(roomId)).thenAnswer((_) async => []);
  });

  test('build_followsWhetherTheUserMayDelete', () async {
    // Arrange
    final container = createContainer(
      canDelete: Stream.fromIterable([false, true]),
    );

    // Act
    final first = await container.read(
      deleteGroupControllerProvider(roomId).future,
    );
    await pumpEventQueue();

    // Assert
    expect(first, isFalse);
    expect(container.read(deleteGroupControllerProvider(roomId)).value, isTrue);
  });

  test('delete_whenAllowed_leavesTheGroup', () async {
    // Arrange
    final container = createContainer();

    // Act
    final outcome = await container
        .read(deleteGroupControllerProvider(roomId).notifier)
        .delete();

    // Assert
    expect(outcome, DeleteGroupOutcome.deleted);
    verify(repository.leaveAndForget(roomId)).called(1);
  });

  test('delete_whenAMemberStays_reportsMembersNotRemoved', () async {
    // Arrange
    when(
      repository.fetchOtherMemberIds(roomId),
    ).thenAnswer((_) async => ['@bob:example.com']);
    when(
      repository.kick(roomId: roomId, userId: '@bob:example.com'),
    ).thenThrow(const DeleteGroupFailedException('boom'));
    final container = createContainer();

    // Act
    final outcome = await container
        .read(deleteGroupControllerProvider(roomId).notifier)
        .delete();

    // Assert
    expect(outcome, DeleteGroupOutcome.membersNotRemoved);
    verifyNever(repository.leaveAndForget(roomId));
  });

  test('delete_whenNotAllowed_reportsFailed', () async {
    // Arrange
    when(repository.canDelete(roomId)).thenReturn(false);
    final container = createContainer();

    // Act
    final outcome = await container
        .read(deleteGroupControllerProvider(roomId).notifier)
        .delete();

    // Assert
    expect(outcome, DeleteGroupOutcome.failed);
  });
}
