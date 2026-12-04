import 'package:flutter_test/flutter_test.dart';
import 'package:mockito/annotations.dart';
import 'package:mockito/mockito.dart';
import 'package:twake_chat/domain/delete_group/repositories/delete_group_repository.dart';
import 'package:twake_chat/domain/delete_group/usecases/watch_can_delete_group_usecase.dart';

import 'watch_can_delete_group_usecase_test.mocks.dart';

@GenerateNiceMocks([MockSpec<DeleteGroupRepository>()])
void main() {
  test('execute_forwardsTheRepositoryStream', () {
    // Arrange
    const roomId = '!room:example.com';
    final repository = MockDeleteGroupRepository();
    when(
      repository.watchCanDelete(roomId),
    ).thenAnswer((_) => Stream.fromIterable([false, true]));

    // Act
    final result = WatchCanDeleteGroupUseCase(repository).execute(roomId);

    // Assert
    expect(result, emitsInOrder([false, true, emitsDone]));
  });
}
