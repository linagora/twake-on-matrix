import 'package:twake_chat/domain/delete_group/repositories/delete_group_repository.dart';

final class WatchCanDeleteGroupUseCase {
  const WatchCanDeleteGroupUseCase(this._repository);

  final DeleteGroupRepository _repository;

  Stream<bool> execute(String roomId) => _repository.watchCanDelete(roomId);
}
