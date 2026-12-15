import 'package:twake_chat/data/delete_group/datasources/delete_group_datasource.dart';
import 'package:twake_chat/domain/delete_group/repositories/delete_group_repository.dart';

final class DeleteGroupRepositoryImpl implements DeleteGroupRepository {
  const DeleteGroupRepositoryImpl(this._datasource);

  final DeleteGroupDatasource _datasource;

  @override
  bool canDelete(String roomId) => _datasource.canDelete(roomId);

  @override
  Stream<bool> watchCanDelete(String roomId) =>
      _datasource.watchCanDelete(roomId);

  @override
  Future<void> close(String roomId) => _datasource.close(roomId);

  @override
  Future<List<String>> fetchOtherMemberIds(String roomId) =>
      _datasource.fetchOtherMemberIds(roomId);

  @override
  Future<void> kick({required String roomId, required String userId}) =>
      _datasource.kick(roomId: roomId, userId: userId);

  @override
  Future<void> leaveAndForget(String roomId) =>
      _datasource.leaveAndForget(roomId);
}
