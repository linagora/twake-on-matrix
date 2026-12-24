import 'dart:async';

import 'package:twake_chat/domain/tasks/entities/task_destination.dart';
import 'package:twake_chat/domain/tasks/entities/created_task.dart';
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

  List<TaskDestination> destinations = const [];
  TasksException? descriptionFailure;
  Completer<void>? gate;
  final created = <(String, String?, String)>[];
  final described = <(String, String)>[];
  var lists = 0;

  @override
  Future<List<TaskDestination>> listDestinations() async {
    lists++;
    final failure = this.failure;
    if (failure != null) throw failure;
    return destinations;
  }

  @override
  Future<CreatedTask> createTask({
    required String boardId,
    required String title,
    String? sectionId,
  }) async {
    created.add((boardId, sectionId, title));
    await gate?.future;
    final failure = this.failure;
    if (failure != null) throw failure;
    return CreatedTask(
      id: 't1',
      boardId: boardId,
      title: title,
      url: Uri.parse('https://tasks.example.com/boards/$boardId?task=DEMO-9'),
    );
  }

  @override
  Future<void> describeTask(CreatedTask task, String markdown) async {
    final failure = descriptionFailure;
    if (failure != null) throw failure;
    described.add((task.id, markdown));
  }
}
