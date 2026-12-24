import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/data/tasks/datasources_impl/tasks_source.provider.dart';
import 'package:twake_chat/domain/drive/entities/drive_id_token.dart';
import 'package:twake_chat/domain/drive/entities/drive_session.dart';
import 'package:twake_chat/domain/tasks/entities/task_board.dart';
import 'package:twake_chat/domain/tasks/exceptions/tasks_exception.dart';
import 'package:twake_chat/providers/clock_provider.dart';
import 'package:twake_chat/providers/drive_session_provider.dart';
import 'package:twake_chat/providers/task_board_provider.dart';

import '../domain/tasks/fake_tasks_source.dart';
import 'fake_active_user_id.dart';

class _FakeSession extends DriveSessionNotifier {
  @override
  DriveSession? build() => null;

  void signIn([String token = 'id']) => state = DriveSession(
    idToken: DriveIdToken(value: token, expiresAt: DateTime.utc(2027)),
    platformUrl: Uri.parse('https://alice.twake.example'),
  );
}

void main() {
  late FakeTasksSource source;
  late DateTime now;

  ProviderContainer container() => ProviderContainer.test(
    retry: (_, _) => null,
    overrides: [
      followFakeActiveUserId(),
      tasksSourceProvider.overrideWithValue(source),
      driveSessionProvider.overrideWith(_FakeSession.new),
      clockProvider.overrideWithValue(() => now),
    ],
  );

  setUp(() {
    now = DateTime.utc(2026, 12, 21, 12);
    source = FakeTasksSource();
  });

  test('two cards of one board share one read', () async {
    final c = container();
    c.listen(taskBoardProvider('b1'), (_, _) {});
    c.listen(taskBoardProvider('b1'), (_, _) {});
    await c.read(taskBoardProvider('b1').future);

    expect(source.reads, ['b1']);
  });

  test('a card shown again within a minute reads nothing', () async {
    final c = container();
    c.listen(taskBoardProvider('b1'), (_, _) {}).close();
    await pumpEventQueue();
    now = now.add(const Duration(seconds: 59));

    c.listen(taskBoardProvider('b1'), (_, _) {});
    await pumpEventQueue();

    expect(source.reads, ['b1']);
  });

  test('a card shown again later reads once more and keeps the old board '
      'meanwhile', () async {
    final c = container();
    c.listen(taskBoardProvider('b1'), (_, _) {}).close();
    await pumpEventQueue();
    now = now.add(taskBoardFreshness);

    final seen = <AsyncValue<TaskBoard>>[];
    c.listen(taskBoardProvider('b1'), (_, value) => seen.add(value));
    c.listen(taskBoardProvider('b1'), (_, _) {});
    await pumpEventQueue();

    expect(source.reads, ['b1', 'b1']);
    expect(seen.every((value) => value.hasValue), isTrue);
  });

  test('a failed read is not tried again within a minute', () async {
    source.failure = const TasksRequestFailed();
    final c = container();
    c.listen(taskBoardProvider('b1'), (_, _) {}).close();
    await pumpEventQueue();
    c.listen(taskBoardProvider('b1'), (_, _) {});
    await pumpEventQueue();
    expect(source.reads, ['b1']);

    now = now.add(taskBoardFreshness);
    c.listen(taskBoardProvider('b1'), (_, _) {});
    await pumpEventQueue();
    expect(source.reads, ['b1', 'b1']);
  });

  _FakeSession sessionOf(ProviderContainer c) =>
      c.read(driveSessionProvider.notifier) as _FakeSession;

  test('a card already on screen shows once the user signs in', () async {
    source.failure = const TasksSignedOut();
    final c = container();
    c.listen(taskBoardProvider('b1'), (_, _) {});
    await pumpEventQueue();
    source.failure = null;

    sessionOf(c).signIn();
    await pumpEventQueue();

    expect(source.reads, ['b1', 'b1']);
    expect(c.read(taskBoardProvider('b1')).hasValue, isTrue);
  });

  test('a board that failed offline is read once the session opens', () async {
    source.failure = const TasksRequestFailed();
    final c = container();
    c.listen(taskBoardProvider('b1'), (_, _) {});
    await pumpEventQueue();
    source.failure = null;

    sessionOf(c).signIn();
    await pumpEventQueue();

    expect(c.read(taskBoardProvider('b1')).hasValue, isTrue);
  });

  test('a renewed session does not read a refused board again', () async {
    source.failure = const TasksSignedOut();
    final c = container();
    c.listen(taskBoardProvider('b1'), (_, _) {});
    await pumpEventQueue();
    sessionOf(c).signIn();
    await pumpEventQueue();

    sessionOf(c).signIn('renewed');
    await pumpEventQueue();

    expect(source.reads, ['b1', 'b1']);
  });

  test('a sign-in leaves a board that was read alone', () async {
    final c = container();
    c.listen(taskBoardProvider('b1'), (_, _) {});
    await pumpEventQueue();

    sessionOf(c).signIn();
    await pumpEventQueue();

    expect(source.reads, ['b1']);
  });

  test('another account reads the board for itself', () async {
    final c = container();
    c.listen(taskBoardProvider('b1'), (_, _) {});
    await pumpEventQueue();

    c.read(fakeActiveUserIdProvider.notifier).switchTo('@bob:example.org');
    await pumpEventQueue();

    expect(source.reads, ['b1', 'b1']);
  });
}
