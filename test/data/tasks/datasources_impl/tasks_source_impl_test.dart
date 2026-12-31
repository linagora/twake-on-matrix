import 'dart:io' show InternetAddress, ServerSocket;

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/data/tasks/datasources_impl/tasks_source_impl.dart';
import 'package:twake_chat/domain/tasks/entities/created_task.dart';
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
          throwsA(isA<TasksException>()),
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

  test('offers no task to a board that is read-only or archived', () async {
    answer = () => jsonResponse({
      'boards': [
        {'id': 'b1', 'name': 'Inbox', 'role': 'admin', 'inbox': true},
        {'id': 'b2', 'name': 'Read', 'role': 'viewer', 'archived': false},
        {'id': 'b3', 'name': 'Old', 'role': 'editor', 'archived': true},
      ],
    });
    final boards = await source(url: tasksUrl).listDestinations();
    expect(boards.map((board) => (board.name, board.acceptsTasks)), [
      ('Inbox', true),
      ('Read', false),
      ('Old', false),
    ]);
    expect(boards.first.isInbox, isTrue);
  });

  test('creates a task and gives its link on the Tasks origin', () async {
    answer = () => jsonResponse({'id': 't9', 'key': 'DEMO-9', 'title': 'New'});
    final task = await source(
      url: tasksUrl,
    ).createTask(boardId: 'b1', title: 'New', sectionId: 's1');

    final request = adapter.requests.single;
    expect(request.method, 'POST');
    expect(request.uri.path, '/api/boards/b1/tasks');
    expect(request.data, {'title': 'New', 'sectionId': 's1'});
    expect(
      task.url.toString(),
      'https://tasks.example.com/boards/b1?task=DEMO-9',
    );
  });

  final lostAnswers = <String, ResponseBody Function()>{
    'a receive timeout': () => throw DioException.receiveTimeout(
      timeout: const Duration(seconds: 120),
      requestOptions: RequestOptions(),
    ),
    'a gateway timeout': () => jsonResponse({}, 504),
    'an unexpected answer': () => jsonResponse({'id': 't9'}),
    'an answer that is not JSON': () => ResponseBody.fromString(
      '<html>',
      200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    ),
  };
  for (final MapEntry(key: name, value: lost) in lostAnswers.entries) {
    test('after $name, the task may exist', () async {
      answer = lost;
      await expectLater(
        source(url: tasksUrl).createTask(boardId: 'b1', title: 'New'),
        throwsA(isA<TaskMayExist>()),
      );
    });
  }

  Future<void> createOn(int port) => TasksSourceImpl(
    dio: Dio(),
    tasksUrl: Uri.parse('http://127.0.0.1:$port'),
    obtainToken: () async => 'tasks-token',
    forgetToken: () {},
  ).createTask(boardId: 'b1', title: 'New');

  test(
    'after a connection cut before the answer, the task may exist',
    () async {
      final server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(server.close);
      server.listen((socket) => socket.listen((_) => socket.close()));
      await expectLater(createOn(server.port), throwsA(isA<TaskMayExist>()));
    },
  );

  test('after a refused connection, the task does not exist', () async {
    final server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    final port = server.port;
    await server.close();
    await expectLater(createOn(port), throwsA(isA<TasksRequestFailed>()));
  });

  final refusals = <String, ResponseBody Function()>{
    'without a connection': () => throw DioException.connectionError(
      requestOptions: RequestOptions(),
      reason: 'offline',
    ),
    'after an error of the server': () => jsonResponse({}, 500),
  };
  for (final MapEntry(key: name, value: refused) in refusals.entries) {
    test('$name, the task does not exist', () async {
      answer = refused;
      await expectLater(
        source(url: tasksUrl).createTask(boardId: 'b1', title: 'New'),
        throwsA(isA<TasksRequestFailed>()),
      );
    });
  }

  test('writes the first version of a description', () async {
    answer = () => jsonResponse({});
    await source(url: tasksUrl).describeTask(
      CreatedTask(id: 't9', boardId: 'b1', title: 'New', url: tasksUrl),
      '> New',
    );
    final request = adapter.requests.single;
    expect(request.method, 'PUT');
    expect(request.uri.path, '/api/boards/b1/tasks/t9/description');
    expect(request.data, {'markdown': '> New', 'version': 0});
  });

  for (final status in [403, 404]) {
    test('answer $status refuses the access', () async {
      answer = () => jsonResponse({}, status);
      await expectLater(
        source(url: tasksUrl).createTask(boardId: 'b1', title: 'New'),
        throwsA(isA<TasksAccessDenied>()),
      );
    });
  }
}
