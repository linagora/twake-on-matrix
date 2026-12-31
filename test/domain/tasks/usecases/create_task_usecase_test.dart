import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/domain/tasks/entities/task_draft.dart';
import 'package:twake_chat/domain/tasks/exceptions/tasks_exception.dart';
import 'package:twake_chat/domain/tasks/usecases/create_task_usecase.dart';

import '../fake_tasks_source.dart';

void main() {
  late FakeTasksSource source;
  late CreateTaskUseCase create;

  setUp(() {
    source = FakeTasksSource();
    create = CreateTaskUseCase(source);
  });

  test('creates the task, then writes its description', () async {
    final task = await create.execute(
      const TaskDraft(title: ' Demo ', description: '> Demo'),
      boardId: 'b1',
      sectionId: 's1',
    );
    expect(source.created, [('b1', 's1', 'Demo')]);
    expect(source.described, [('t1', '> Demo')]);
    expect(task.isDescribed, isTrue);
  });

  test('writes no empty description', () async {
    await create.execute(
      const TaskDraft(title: 'Demo', description: ' \n'),
      boardId: 'b1',
    );
    expect(source.created, [('b1', null, 'Demo')]);
    expect(source.described, isEmpty);
  });

  test('a task that exists is reported even without its description', () async {
    source.descriptionFailure = const TasksRequestFailed();
    final task = await create.execute(
      const TaskDraft(title: 'Demo', description: '> Demo'),
      boardId: 'b1',
    );
    expect(task.isDescribed, isFalse);
  });

  test('a refused creation writes nothing more', () async {
    source.failure = const TasksAccessDenied();
    await expectLater(
      create.execute(
        const TaskDraft(title: 'Demo', description: '> Demo'),
        boardId: 'b1',
      ),
      throwsA(isA<TasksAccessDenied>()),
    );
    expect(source.described, isEmpty);
  });
}
