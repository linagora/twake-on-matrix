import 'package:twake_chat/domain/tasks/entities/task_board.dart';
import 'package:twake_chat/domain/tasks/exceptions/tasks_exception.dart';
import 'package:twake_chat/domain/tasks/sources/tasks_source.dart';

class FakeTasksSource implements TasksSource {
  final reads = <String>[];
  TasksException? failure;
  TaskBoard board = const TaskBoard(id: 'b1', sections: [], tasksByKey: {});

  @override
  Future<TaskBoard> readBoard(String boardId) async {
    reads.add(boardId);
    final failure = this.failure;
    if (failure != null) throw failure;
    return board;
  }
}
