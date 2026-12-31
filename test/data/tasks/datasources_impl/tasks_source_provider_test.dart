import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/data/drive/sources/drive_dio.provider.dart';
import 'package:twake_chat/domain/drive/entities/sso_access_token.dart';
import 'package:twake_chat/domain/tasks/entities/task_draft.dart';
import 'package:twake_chat/domain/tasks/exceptions/tasks_exception.dart';
import 'package:twake_chat/domain/tasks/usecases/create_task_usecase.provider.dart';
import 'package:twake_chat/providers/active_user_id_provider.dart';
import 'package:twake_chat/providers/tasks_token_provider.dart';
import 'package:twake_chat/providers/tasks_url_provider.dart';

import '../../../providers/fake_active_user_id.dart';
import '../../drive/support/fake_http_adapter.dart';

class _FakeToken extends TasksToken {
  _FakeToken(this._onForget);

  final void Function() _onForget;

  @override
  SsoAccessToken? build() => null;

  @override
  Future<String> obtain() async => 'token of ${ref.read(activeUserIdProvider)}';

  @override
  void forget() => _onForget();
}

void main() {
  const draft = TaskDraft(title: 'New', description: 'Why');
  late ProviderContainer c;
  late FakeHttpAdapter adapter;
  late int status;
  late bool switches;
  late int forgotten;

  setUp(() {
    status = 200;
    switches = false;
    forgotten = 0;
    adapter = FakeHttpAdapter((_) {
      if (switches) {
        c.read(fakeActiveUserIdProvider.notifier).switchTo('@bob:example.org');
      }
      return jsonResponse({'id': 't9', 'key': 'B-9', 'title': 'New'}, status);
    });
    c = ProviderContainer.test(
      retry: (_, _) => null,
      overrides: [
        followFakeActiveUserId(),
        tasksUrlProvider.overrideWithValue(
          Uri.parse('https://tasks.example.com'),
        ),
        driveDioProvider.overrideWithValue(Dio()..httpClientAdapter = adapter),
        tasksTokenProvider.overrideWith(() => _FakeToken(() => forgotten++)),
      ],
    );
  });

  List<(String, Object?)> sent() => [
    for (final request in adapter.requests)
      (request.method, request.headers['Authorization']),
  ];

  test('one account writes the task and its description', () async {
    final task = await c
        .read(createTaskUseCaseProvider)
        .execute(draft, boardId: 'b1');

    expect(task.isDescribed, isTrue);
    expect(sent(), [
      ('POST', 'Bearer token of @alice:example.org'),
      ('PUT', 'Bearer token of @alice:example.org'),
    ]);
  });

  test('an account opened meanwhile never writes the description', () async {
    switches = true;

    final task = await c
        .read(createTaskUseCaseProvider)
        .execute(draft, boardId: 'b1');

    expect(task.isDescribed, isFalse);
    expect(sent(), [('POST', 'Bearer token of @alice:example.org')]);
  });

  test('a late refusal keeps the token of the next account', () async {
    switches = true;
    status = 401;

    await expectLater(
      c.read(createTaskUseCaseProvider).execute(draft, boardId: 'b1'),
      throwsA(isA<TasksRequestFailed>()),
    );

    expect(forgotten, 0);
  });
}
