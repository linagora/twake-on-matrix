import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/domain/tasks/entities/task_destination.dart';
import 'package:twake_chat/domain/tasks/usecases/list_task_destinations_usecase.dart';

import '../fake_tasks_source.dart';

TaskDestination _board(
  String id, {
  bool isInbox = false,
  bool acceptsTasks = true,
}) => TaskDestination(
  boardId: id,
  name: id,
  isInbox: isInbox,
  acceptsTasks: acceptsTasks,
);

void main() {
  test('offers the inbox first and no board that takes no task', () async {
    final source = FakeTasksSource()
      ..destinations = [
        _board('b1'),
        _board('read-only', acceptsTasks: false),
        _board('inbox', isInbox: true),
        _board('b2'),
      ];
    final offered = await ListTaskDestinationsUseCase(source).execute();
    expect(offered.map((board) => board.boardId), ['inbox', 'b1', 'b2']);
  });
}
