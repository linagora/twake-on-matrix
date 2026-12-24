import 'package:twake_chat/domain/tasks/entities/task_board.dart';
import 'package:twake_chat/domain/tasks/sources/tasks_source.dart';

class ReadTaskBoardUseCase {
  const ReadTaskBoardUseCase(this._source);

  final TasksSource _source;

  Future<TaskBoard> execute(String boardId) => _source.readBoard(boardId);
}
