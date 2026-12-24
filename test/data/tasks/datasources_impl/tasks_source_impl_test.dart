import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/data/tasks/datasources_impl/tasks_source_impl.dart';
import 'package:twake_chat/domain/tasks/exceptions/tasks_exception.dart';

import '../../drive/support/fake_http_adapter.dart';

void main() {
  final tasksUrl = Uri.parse('https://tasks.example.com');
  late ResponseBody Function() answer;
  late FakeHttpAdapter adapter;
  late int tokensAsked;
  late int tokensForgotten;

  Map<String, Object?> task([Map<String, Object?> extra = const {}]) => {
    'id': 't1',
    'key': 'DEMO-1',
    'title': 'Write the notes',
    'sectionId': 's1',
    'dueDate': '2027-01-08',
    'completedAt': null,
    'assignees': [
      {'userId': 'u1', 'name': 'Alice', 'email': 'alice@example.com'},
      {'userId': 'u2', 'name': null, 'email': 'bob@example.com'},
    ],
    ...extra,
  };

  Map<String, Object?> board(List<Object> tasks) => {
    'id': 'b1',
    'sections': [
      {'id': 's1', 'name': 'To do', 'category': 'unstarted'},
    ],
    'tasks': tasks,
  };

  TasksSourceImpl source({Uri? url}) => TasksSourceImpl(
    dio: Dio()..httpClientAdapter = adapter,
    tasksUrl: url,
    obtainToken: () async {
      tokensAsked++;
      return 'tasks-token';
    },
    forgetToken: () => tokensForgotten++,
  );

  setUp(() {
    tokensAsked = 0;
    tokensForgotten = 0;
    answer = () => jsonResponse(board([task()]));
    adapter = FakeHttpAdapter((_) => answer());
  });

  test('reads a board with the token of Tasks, on its own origin', () async {
    final read = await source(url: tasksUrl).readBoard('b/1');

    final request = adapter.requests.single;
    expect(
      request.uri.toString(),
      'https://tasks.example.com/api/boards/b%2F1',
    );
    expect(request.headers['Authorization'], 'Bearer tasks-token');
    expect(request.followRedirects, isFalse);
    final summary = read.tasksByKey['DEMO-1']!;
    expect(summary.title, 'Write the notes');
    expect(summary.assignees, ['Alice', 'bob@example.com']);
    expect(summary.dueDate, DateTime(2027, 1, 8));
    expect(summary.isDone, isFalse);
    expect(read.sectionNameOf(summary), 'To do');
  });

  test('a completed task without section or due date is done', () async {
    answer = () => jsonResponse(
      board([
        task({
          'sectionId': null,
          'dueDate': null,
          'completedAt': '2026-12-21T10:00:00Z',
        }),
      ]),
    );

    final read = await source(url: tasksUrl).readBoard('b1');

    final summary = read.tasksByKey['DEMO-1']!;
    expect(summary.isDone, isTrue);
    expect(summary.dueDate, isNull);
    expect(read.sectionNameOf(summary), isNull);
  });

  test('asks for no token when the server names no Tasks', () async {
    await expectLater(
      source().readBoard('b1'),
      throwsA(isA<TasksRequestFailed>()),
    );
    expect(tokensAsked, 0);
    expect(adapter.requests, isEmpty);
  });

  for (final (status, forgotten) in [(401, 1), (404, 0), (302, 0), (500, 0)]) {
    test(
      'answer $status fails and forgets the token $forgotten time',
      () async {
        answer = () => jsonResponse({'error': 'no'}, status);

        await expectLater(
          source(url: tasksUrl).readBoard('b1'),
          throwsA(isA<TasksRequestFailed>()),
        );
        expect(tokensForgotten, forgotten);
      },
    );
  }

  test('an unexpected board fails as a refused one', () async {
    answer = () => jsonResponse({'id': 'b1'});

    await expectLater(
      source(url: tasksUrl).readBoard('b1'),
      throwsA(isA<TasksRequestFailed>()),
    );
  });
}
