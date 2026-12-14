import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/domain/delete_group/exceptions/delete_group_exception.dart';
import 'package:twake_chat/domain/delete_group/usecases/delete_group_usecase.provider.dart';
import 'package:twake_chat/domain/delete_group/usecases/watch_can_delete_group_usecase.provider.dart';

part 'delete_group_controller.g.dart';

enum DeleteGroupOutcome { deleted, membersNotRemoved, failed }

/// Whether the current user may delete the group.
@riverpod
class DeleteGroupController extends _$DeleteGroupController {
  @override
  Stream<bool> build(String roomId) =>
      ref.watch(watchCanDeleteGroupUseCaseProvider).execute(roomId);

  Future<DeleteGroupOutcome> delete({
    void Function(int current, int total)? onRemovingMember,
  }) async {
    try {
      await ref
          .read(deleteGroupUseCaseProvider)
          .execute(roomId, onRemovingMember: onRemovingMember);
      return DeleteGroupOutcome.deleted;
    } on DeleteGroupMembersNotRemovedException {
      return DeleteGroupOutcome.membersNotRemoved;
    } on DeleteGroupException {
      return DeleteGroupOutcome.failed;
    }
  }
}
