import 'package:twake_chat/domain/tasks/entities/task_board.dart';

abstract interface class TasksSource {
  Future<TaskBoard> readBoard(String boardId);
}
