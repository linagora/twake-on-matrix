import 'package:flutter_test/flutter_test.dart';
import 'package:mockito/annotations.dart';
import 'package:mockito/mockito.dart';
import 'package:twake_chat/data/delete_group/datasources/delete_group_datasource.dart';
import 'package:twake_chat/data/delete_group/repositories/delete_group_repository_impl.dart';

import 'delete_group_repository_impl_test.mocks.dart';

@GenerateNiceMocks([MockSpec<DeleteGroupDatasource>()])
void main() {
  const roomId = '!room:example.com';
  const bob = '@bob:example.com';

  late MockDeleteGroupDatasource datasource;
  late DeleteGroupRepositoryImpl repository;

  setUp(() {
    datasource = MockDeleteGroupDatasource();
    repository = DeleteGroupRepositoryImpl(datasource);
  });

  test('canDelete_always_readsTheDatasource', () {
    // Arrange
    when(datasource.canDelete(roomId)).thenReturn(true);

    // Act & Assert
    expect(repository.canDelete(roomId), isTrue);
  });

  test('fetchOtherMemberIds_always_readsTheDatasource', () async {
    // Arrange
    when(datasource.fetchOtherMemberIds(roomId)).thenAnswer((_) async => [bob]);

    // Act
    final ids = await repository.fetchOtherMemberIds(roomId);

    // Assert
    expect(ids, [bob]);
  });

  test('close_kick_leaveAndForget_delegateToTheDatasource', () async {
    // Act
    await repository.close(roomId);
    await repository.kick(roomId: roomId, userId: bob);
    await repository.leaveAndForget(roomId);

    // Assert
    verifyInOrder([
      datasource.close(roomId),
      datasource.kick(roomId: roomId, userId: bob),
      datasource.leaveAndForget(roomId),
    ]);
  });
}
