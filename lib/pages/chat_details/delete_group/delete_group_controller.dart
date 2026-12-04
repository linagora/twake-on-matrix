import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/domain/delete_group/usecases/delete_group_usecase.provider.dart';
import 'package:twake_chat/domain/delete_group/usecases/watch_can_delete_group_usecase.provider.dart';

part 'delete_group_controller.g.dart';

/// Whether the current user may delete the group.
@riverpod
class DeleteGroupController extends _$DeleteGroupController {
  @override
  Stream<bool> build(String roomId) =>
      ref.watch(watchCanDeleteGroupUseCaseProvider).execute(roomId);

  /// Throws a `DeleteGroupException` when the group is not deleted.
  Future<void> delete() => ref.read(deleteGroupUseCaseProvider).execute(roomId);
}
