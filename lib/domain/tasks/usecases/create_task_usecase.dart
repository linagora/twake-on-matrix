import 'package:twake_chat/domain/tasks/entities/created_task.dart';
import 'package:twake_chat/domain/tasks/entities/task_draft.dart';
import 'package:twake_chat/domain/tasks/exceptions/tasks_exception.dart';
import 'package:twake_chat/domain/tasks/sources/tasks_source.dart';

class CreateTaskUseCase {
  const CreateTaskUseCase(this._source);

  final TasksSource _source;

  Future<CreatedTask> execute(
    TaskDraft draft, {
    required String boardId,
    String? sectionId,
  }) async {
    final task = await _source.createTask(
      boardId: boardId,
      sectionId: sectionId,
      title: draft.title.trim(),
    );
    final description = draft.description.trim();
    if (description.isEmpty) return task;
    try {
      await _source.describeTask(task, description);
      return task;
    } on TasksException {
      return task.copyWith(isDescribed: false);
    }
  }
}
