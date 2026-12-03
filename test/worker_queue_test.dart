import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/utils/manager/download_manager/downloading_worker_queue.dart';
import 'package:twake_chat/utils/task_queue/task.dart';

const _taskDuration = Duration(seconds: 2);
const _almostTaskDuration = Duration(milliseconds: 1999);
const _pastTaskDuration = Duration(milliseconds: 2001);

/// What the tasks of one test did: [ran] when the work finished,
/// [completed] when `onTaskCompleted` finished.
class _Log {
  final ran = <int>[];
  final completed = <int>[];
}

/// Task number [number] works for 2 s, then logs itself. A [completionDelay]
/// makes `onTaskCompleted` asynchronous.
Task _task(
  _Log log,
  int number, {
  String? id,
  Duration completionDelay = Duration.zero,
}) {
  return Task(
    id: id ?? '$number',
    runnable: () async => Future.delayed(_taskDuration, () {
      log.ran.add(number);
      return number;
    }),
    onTaskCompleted: () async {
      if (completionDelay > Duration.zero) {
        await Future.delayed(completionDelay);
      }
      log.completed.add(number);
    },
  );
}

/// [count] tasks numbered from 1, with [idOf] giving the id of each number.
List<Task> _tasks(
  _Log log,
  int count, {
  String Function(int number)? idOf,
  Duration completionDelay = Duration.zero,
}) => [
  for (var n = 1; n <= count; n++)
    _task(log, n, id: idOf?.call(n), completionDelay: completionDelay),
];

void _addAll(DownloadWorkerQueue queue, List<Task> tasks) =>
    unawaited(Future.wait(tasks.map(queue.addTask)));

/// Runs [body] in fake time: no real wait, the queue and the tasks are
/// created inside the zone, and every expect runs synchronously.
void _queueTest(
  String description,
  void Function(FakeAsync time, DownloadWorkerQueue queue, _Log log) body,
) {
  test(description, () {
    fakeAsync((time) => body(time, DownloadWorkerQueue(), _Log()));
  });
}

/// Lets every pending timer fire, then checks both lists.
void _expectFinal(FakeAsync time, _Log log, List<int> expected) {
  time.flushTimers();
  expect(log.ran, expected);
  expect(log.completed, expected);
}

/// Task 1 lasts 2 s: the queue still holds 3 tasks at 1 s and 1999 ms, and
/// only 2 at 2001 ms, so no check sits on the boundary.
void _expectFirstTaskEndsAtTwoSeconds(FakeAsync time, DownloadWorkerQueue q) {
  time.elapse(const Duration(seconds: 1));
  expect(q.queue.length, 3);
  time.elapse(_almostTaskDuration - const Duration(seconds: 1));
  expect(q.queue.length, 3);
  time.elapse(_pastTaskDuration - _almostTaskDuration);
  expect(q.queue.length, 2);
}

void _orderSpecs() {
  _queueTest(
    '''
      WHEN add 4 tasks without any cancel or error in worker queue,
      SHOULD completed tasks should be order and in time
    ''',
    (time, queue, log) {
      _tasks(log, 4).forEach(queue.addTask);

      _expectFirstTaskEndsAtTwoSeconds(time, queue);

      _expectFinal(time, log, [1, 2, 3, 4]);
    },
  );

  _queueTest(
    '''
      WHEN add 4 tasks consecutively,
      THEN there is an error task while the other task is running
      SHOULD completed tasks should be order
    ''',
    (time, queue, log) {
      final errors = <String>[];
      final tasks = _tasks(log, 4);
      tasks[1] = Task(
        id: '2',
        runnable: () async {
          await Future.delayed(const Duration(seconds: 1));
          errors.add('task2 error');
          throw Exception('task2 error');
        },
        onTaskCompleted: () => log.completed.add(2),
      );

      tasks.forEach(queue.addTask);
      time.flushTimers();

      // Task 2 failed, so it is not in `ran`, but its onTaskCompleted still
      // runs after the error.
      expect(log.ran, [1, 3, 4]);
      expect(log.completed, [1, 2, 3, 4]);
      expect(errors, ['task2 error']);
    },
  );

  _queueTest(
    '''
      WHEN a task is processing in queue with 4 tasks
      THEN add a new task to the queue
      SHOULD the new task should be added to the end of the queue
    ''',
    (time, queue, log) {
      _tasks(log, 4).forEach(queue.addTask);

      time.elapse(const Duration(seconds: 1));
      expect(queue.queue.length, 3);

      queue.addTask(_task(log, 5));
      expect(queue.queue.length, 4);
      expect(queue.queue.last.id, '5');

      _expectFinal(time, log, [1, 2, 3, 4, 5]);
    },
  );
}

void _duplicateIdSpecs() {
  _queueTest(
    '''
      WHEN add 4 tasks with the same task id to the worker queue,
      SHOULD the queue executes task in order and consider the duplicate task id as normal task
    ''',
    (time, queue, log) {
      _tasks(log, 4, idOf: (_) => '1').forEach(queue.addTask);

      _expectFirstTaskEndsAtTwoSeconds(time, queue);
      expect(queue.queue.first.id, '1');

      _expectFinal(time, log, [1, 2, 3, 4]);
    },
  );

  _queueTest(
    '''
      WHEN add 4 tasks with the same task id to the worker queue,
      THEN in task complete, there is async task
      SHOULD async task do not block any task in the queue
    ''',
    (time, queue, log) {
      _tasks(
        log,
        4,
        idOf: (_) => '1',
        completionDelay: const Duration(seconds: 1),
      ).forEach(queue.addTask);

      // The last task ends at 8 s, its async completion only at 9 s.
      time.elapse(const Duration(milliseconds: 8500));
      expect(log.ran, [1, 2, 3, 4]);
      expect(log.completed, [1, 2, 3]);

      _expectFinal(time, log, [1, 2, 3, 4]);
    },
  );

  _queueTest(
    '''
      WHEN add 4 tasks at once to the queue using Future.wait
      SHOULD the tasks are executed in order and the queue is empty after all tasks are completed
    ''',
    (time, queue, log) {
      _addAll(queue, _tasks(log, 4, idOf: (_) => '1'));

      time.elapse(const Duration(seconds: 1));
      expect(queue.queue.length, 3);
      expect(queue.queue.first.id, '1');

      _expectFinal(time, log, [1, 2, 3, 4]);
      expect(queue.queue, isEmpty);
    },
  );
}

/// The tasks removed from the queue, and the queue left after the removal:
/// its length and the id of its head (null when it is empty).
typedef _Removal = ({List<String> ids, int length, String? head});

/// Task 1 is processing at 1 s, the [removal] happens and only the [expected]
/// tasks run. Task n has id n - 1.
void _removeTest(
  String description,
  int count,
  _Removal removal,
  List<int> expected,
) {
  _queueTest(description, (time, queue, log) {
    _addAll(queue, _tasks(log, count, idOf: (n) => '${n - 1}'));
    time.elapse(const Duration(seconds: 1));

    removal.ids.forEach(queue.clearTaskInQueue);
    expect(queue.queue.length, removal.length);
    expect(queue.queue.firstOrNull?.id, removal.head);

    _expectFinal(time, log, expected);
  });
}

void _removeSpecs() {
  _queueTest(
    '''
      WHEN add 4 tasks to the worker queue
      THEN task 1 is processing
      THEN remove the last task from the queue
      SHOULD the queue executes task except the removed task
    ''',
    (time, queue, log) {
      _addAll(queue, _tasks(log, 4, idOf: (_) => '1'));
      time.elapse(const Duration(seconds: 1));

      queue.queue.removeLast();
      expect(queue.queue.length, 2);
      expect(queue.queue.first.id, '1');

      _expectFinal(time, log, [1, 2, 3]);
    },
  );

  _removeTest(
    '''
      WHEN add 2 tasks to the worker queue
      THEN task 1 is processing
      THEN remove the task 2 from the queue
      SHOULD the queue executes task except the removed task
    ''',
    2,
    (ids: ['1'], length: 0, head: null),
    [1],
  );

  _removeTest(
    '''
      WHEN add 4 tasks to the worker queue
      THEN task 1 is processing
      THEN remove the task 2 and task 3 from the queue
      SHOULD the queue executes task except the removed task
    ''',
    4,
    (ids: ['1', '2'], length: 1, head: '3'),
    [1, 4],
  );

  _removeTest(
    '''
      WHEN add 4 tasks to the worker queue
      THEN task 1 is processing
      THEN remove remaining tasks from the queue
      SHOULD the queue executes task except the removed task
    ''',
    4,
    (ids: ['1', '2', '3'], length: 0, head: null),
    [1],
  );
}

void main() {
  group('worker queue test', () {
    _orderSpecs();
    _duplicateIdSpecs();
    _removeSpecs();
  });
}
