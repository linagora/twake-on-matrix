import 'package:twake_chat/domain/delete_group/exceptions/delete_group_exception.dart';
import 'package:twake_chat/domain/delete_group/repositories/delete_group_repository.dart';

final class DeleteGroupUseCase {
  const DeleteGroupUseCase(this._repository);

  final DeleteGroupRepository _repository;

  /// Stops before leaving when a member could not be removed, so that trying
  /// again removes the rest.
  Future<void> execute(
    String roomId, {
    void Function(int current, int total)? onRemovingMember,
  }) async {
    if (!_repository.canDelete(roomId)) {
      throw const DeleteGroupPermissionDeniedException();
    }
    await _repository.close(roomId);
    final notRemoved = <String>[];
    final userIds = await _repository.fetchOtherMemberIds(roomId);
    for (final (index, userId) in userIds.indexed) {
      onRemovingMember?.call(index + 1, userIds.length);
      try {
        await _repository.kick(roomId: roomId, userId: userId);
      } on DeleteGroupException {
        notRemoved.add(userId);
      }
    }
    if (notRemoved.isNotEmpty) {
      throw DeleteGroupMembersNotRemovedException(notRemoved);
    }
    await _repository.leaveAndForget(roomId);
  }
}
