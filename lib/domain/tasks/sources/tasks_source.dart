import 'package:twake_chat/domain/tasks/entities/task_destination.dart';
import 'package:twake_chat/domain/tasks/entities/created_task.dart';
import 'package:twake_chat/domain/tasks/entities/task_board.dart';

abstract interface class TasksSource {
  Future<TaskBoard> readBoard(String boardId);

  Future<List<TaskDestination>> listDestinations();

  Future<CreatedTask> createTask({
    required String boardId,
    required String title,
    String? sectionId,
  });

  Future<void> describeTask(CreatedTask task, String markdown);
}
