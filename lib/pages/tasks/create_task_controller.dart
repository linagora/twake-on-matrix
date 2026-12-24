import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/domain/drive/exceptions/drive_exception.dart';
import 'package:twake_chat/domain/tasks/entities/created_task.dart';
import 'package:twake_chat/domain/tasks/entities/task_draft.dart';
import 'package:twake_chat/domain/tasks/exceptions/tasks_exception.dart';
import 'package:twake_chat/domain/tasks/usecases/create_task_usecase.provider.dart';
import 'package:twake_chat/pages/tasks/create_task_state.dart';
import 'package:twake_chat/pages/tasks/providers/task_destinations_provider.dart';
import 'package:twake_chat/providers/drive_session_provider.dart';
import 'package:twake_chat/providers/task_board_provider.dart';

part 'create_task_controller.g.dart';

@riverpod
class CreateTaskController extends _$CreateTaskController {
  @override
  CreateTaskState build(Object formId) => const CreateTaskState.editing();

  Future<CreatedTask?> submit(
    TaskDraft draft, {
    required String boardId,
    String? sectionId,
  }) async {
    if (state is! CreateTaskEditing) return null;
    state = const CreateTaskState.submitting();
    final link = ref.keepAlive();
    try {
      final task = await ref
          .read(createTaskUseCaseProvider)
          .execute(draft, boardId: boardId, sectionId: sectionId);
      if (ref.mounted) {
        ref.invalidate(taskBoardProvider(boardId));
        state = const CreateTaskState.editing();
      }
      return task;
    } on TasksException catch (failure) {
      if (ref.mounted) state = CreateTaskState.editing(failure: failure);
      rethrow;
    } finally {
      link.close();
    }
  }

  Future<void> connect() async {
    final before = state;
    if (before is! CreateTaskEditing) return;
    state = const CreateTaskState.connecting();
    try {
      await ref.read(driveSessionProvider.notifier).renew();
    } on DriveException catch (failure) {
      if (ref.mounted) state = before.copyWith(signInFailure: failure);
      return;
    }
    if (!ref.mounted) return;
    state = const CreateTaskState.editing();
    ref.invalidate(taskBoardProvider);
    if (!ref.read(taskDestinationsProvider).hasValue) {
      ref.invalidate(taskDestinationsProvider);
    }
  }
}
