import 'package:flutter_test/flutter_test.dart';
import 'package:mockito/annotations.dart';
import 'package:mockito/mockito.dart';
import 'package:twake_chat/domain/delete_group/exceptions/delete_group_exception.dart';
import 'package:twake_chat/domain/delete_group/repositories/delete_group_repository.dart';
import 'package:twake_chat/domain/delete_group/usecases/delete_group_usecase.dart';

import 'delete_group_usecase_test.mocks.dart';

@GenerateNiceMocks([MockSpec<DeleteGroupRepository>()])
void main() {
  const roomId = '!room:example.com';
  const bob = '@bob:example.com';
  const charlie = '@charlie:example.com';

  late MockDeleteGroupRepository repository;
  late DeleteGroupUseCase useCase;

  setUp(() {
    repository = MockDeleteGroupRepository();
    when(repository.canDelete(roomId)).thenReturn(true);
    when(repository.close(roomId)).thenAnswer((_) async {});
    when(
      repository.fetchOtherMemberIds(roomId),
    ).thenAnswer((_) async => [bob, charlie]);
    when(
      repository.kick(roomId: roomId, userId: anyNamed('userId')),
    ).thenAnswer((_) async {});
    when(repository.leaveAndForget(roomId)).thenAnswer((_) async {});
    useCase = DeleteGroupUseCase(repository);
  });

  test('execute_whenAllowed_closesKicksEveryoneThenLeaves', () async {
    // Act
    await useCase.execute(roomId);

    // Assert
    verifyInOrder([
      repository.close(roomId),
      repository.kick(roomId: roomId, userId: bob),
      repository.kick(roomId: roomId, userId: charlie),
      repository.leaveAndForget(roomId),
    ]);
  });

  test('execute_reportsEachMemberBeforeRemovingThem', () async {
    // Arrange
    final reported = <(int, int)>[];
    when(
      repository.kick(roomId: roomId, userId: anyNamed('userId')),
    ).thenAnswer((invocation) async => reported.add((-1, -1)));

    // Act
    await useCase.execute(
      roomId,
      onRemovingMember: (current, total) => reported.add((current, total)),
    );

    // Assert
    expect(reported, [(1, 2), (-1, -1), (2, 2), (-1, -1)]);
  });

  test('execute_whenNotAllowed_throwsAndChangesNothing', () async {
    // Arrange
    when(repository.canDelete(roomId)).thenReturn(false);

    // Act & Assert
    await expectLater(
      useCase.execute(roomId),
      throwsA(isA<DeleteGroupPermissionDeniedException>()),
    );
    verifyNever(repository.close(any));
    verifyNever(repository.leaveAndForget(any));
  });

  for (final (step, failStep) in [
    (
      'Closing',
      () => when(
        repository.close(roomId),
      ).thenThrow(const DeleteGroupFailedException('boom')),
    ),
    (
      'FetchingMembers',
      () => when(
        repository.fetchOtherMemberIds(roomId),
      ).thenThrow(const DeleteGroupFailedException('offline')),
    ),
  ]) {
    test('execute_when${step}Fails_removesNobodyAndStays', () async {
      // Arrange
      failStep();

      // Act & Assert
      await expectLater(
        useCase.execute(roomId),
        throwsA(isA<DeleteGroupFailedException>()),
      );
      verifyNever(
        repository.kick(roomId: anyNamed('roomId'), userId: anyNamed('userId')),
      );
      verifyNever(repository.leaveAndForget(any));
    });
  }

  test('execute_whenOneKickFails_kicksTheOthersAndStaysInTheGroup', () async {
    // Arrange
    when(
      repository.kick(roomId: roomId, userId: bob),
    ).thenThrow(const DeleteGroupPermissionDeniedException());

    // Act & Assert
    await expectLater(
      useCase.execute(roomId),
      throwsA(
        isA<DeleteGroupMembersNotRemovedException>().having(
          (e) => e.userIds,
          'userIds',
          [bob],
        ),
      ),
    );
    verify(repository.kick(roomId: roomId, userId: charlie)).called(1);
    verifyNever(repository.leaveAndForget(any));
  });

  test('execute_whenNobodyElseIsLeft_leavesAtOnce', () async {
    // Arrange
    when(repository.fetchOtherMemberIds(roomId)).thenAnswer((_) async => []);

    // Act
    await useCase.execute(roomId);

    // Assert
    verifyNever(
      repository.kick(roomId: anyNamed('roomId'), userId: anyNamed('userId')),
    );
    verify(repository.leaveAndForget(roomId)).called(1);
  });

  test('execute_whenLeavingFailsAfterAllKicks_throwsFailed', () async {
    // Arrange
    when(
      repository.leaveAndForget(roomId),
    ).thenThrow(const DeleteGroupFailedException('offline'));

    // Act & Assert
    await expectLater(
      useCase.execute(roomId),
      throwsA(isA<DeleteGroupFailedException>()),
    );
    verify(repository.kick(roomId: roomId, userId: bob)).called(1);
    verify(repository.kick(roomId: roomId, userId: charlie)).called(1);
  });

  test('execute_afterAPartialRun_removesOnlyWhoIsLeftThenLeaves', () async {
    // Arrange
    when(
      repository.kick(roomId: roomId, userId: bob),
    ).thenThrow(const DeleteGroupFailedException('rate limited'));
    await expectLater(
      useCase.execute(roomId),
      throwsA(isA<DeleteGroupMembersNotRemovedException>()),
    );
    when(repository.kick(roomId: roomId, userId: bob)).thenAnswer((_) async {});
    when(repository.fetchOtherMemberIds(roomId)).thenAnswer((_) async => [bob]);
    clearInteractions(repository);

    // Act
    await useCase.execute(roomId);

    // Assert
    verifyInOrder([
      repository.close(roomId),
      repository.kick(roomId: roomId, userId: bob),
      repository.leaveAndForget(roomId),
    ]);
    verifyNever(repository.kick(roomId: roomId, userId: charlie));
  });
}
