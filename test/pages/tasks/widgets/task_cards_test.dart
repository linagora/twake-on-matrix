import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/data/repository/media/media_repository.provider.dart';
import 'package:twake_chat/data/tasks/datasources_impl/tasks_source.provider.dart';
import 'package:twake_chat/di/global/get_it_initializer.dart';
import 'package:twake_chat/domain/tasks/entities/task_board.dart';
import 'package:twake_chat/domain/tasks/exceptions/tasks_exception.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/tasks/widgets/task_card.dart';
import 'package:twake_chat/providers/tasks_url_provider.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';
import 'package:twake_chat/widgets/twake_components/twake_preview_link/twake_link_preview.dart';
import 'package:twake_chat/widgets/twake_components/twake_preview_link/twake_link_preview_item.dart';

import '../../../domain/preview_url/fake_media_repository.dart';
import '../../../domain/tasks/fake_tasks_source.dart';
import '../../../fake_client.dart';
import '../../../providers/fake_active_user_id.dart';

void main() {
  const link = 'https://tasks.example.com/boards/b1?task=DEMO-1';
  late Client client;
  late FakeMediaRepository previews;
  late FakeTasksSource tasks;

  setUpAll(() async {
    client = await getClient();
    if (!getIt.isRegistered<ResponsiveUtils>()) {
      getIt.registerSingleton(ResponsiveUtils());
    }
  });

  setUp(() {
    previews = FakeMediaRepository();
    tasks = FakeTasksSource()
      ..board = TaskBoard(
        id: 'b1',
        sections: const [TaskSection(id: 's1', name: 'In progress')],
        tasksByKey: {
          'DEMO-1': TaskSummary(
            key: 'DEMO-1',
            title: 'Write the notes',
            isDone: false,
            assignees: const ['Alice', 'Bob'],
            sectionId: 's1',
            dueDate: DateTime(2027, 1, 8),
          ),
          'DEMO-2': const TaskSummary(
            key: 'DEMO-2',
            title: 'Old work',
            isDone: true,
            assignees: [],
          ),
        },
      );
  });

  Future<void> pumpMessage(
    WidgetTester tester,
    String body, {
    bool encrypted = false,
    String? tasksUrl = 'https://tasks.example.com',
  }) async {
    final room = Room(id: '!room:example.org', client: client);
    if (encrypted) {
      room.setState(
        StrippedStateEvent(
          type: EventTypes.Encryption,
          content: {'algorithm': AlgorithmTypes.megolmV1AesSha2},
          senderId: '@alice:example.org',
          stateKey: '',
        ),
      );
    }
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: ProviderContainer.test(
          retry: (_, _) => null,
          overrides: [
            followFakeActiveUserId(),
            mediaRepositoryProvider.overrideWithValue(previews),
            tasksSourceProvider.overrideWithValue(tasks),
            tasksUrlProvider.overrideWithValue(
              tasksUrl == null ? null : Uri.parse(tasksUrl),
            ),
          ],
        ),
        child: MaterialApp(
          localizationsDelegates: L10n.localizationsDelegates,
          supportedLocales: L10n.supportedLocales,
          theme: ThemeData(extensions: [LinagoraTextThemeExtension.material()]),
          home: Scaffold(
            body: SingleChildScrollView(
              child: TwakeLinkPreview(
                event: Event(
                  content: {'body': body, 'msgtype': MessageTypes.Text},
                  type: EventTypes.Message,
                  eventId: r'$link',
                  senderId: '@bob:example.org',
                  originServerTs: DateTime.fromMillisecondsSinceEpoch(0),
                  room: room,
                ),
                localizedBody: body,
                ownMessage: false,
                fontSize: 14,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
  }

  for (final encrypted in [false, true]) {
    testWidgets('shows the task and never previews its link '
        '(encrypted: $encrypted)', (tester) async {
      await pumpMessage(tester, 'Look: $link', encrypted: encrypted);

      expect(find.text('DEMO-1'), findsOneWidget);
      expect(find.text('Write the notes'), findsOneWidget);
      expect(find.text('In progress'), findsOneWidget);
      expect(find.text('Alice, Bob'), findsOneWidget);
      expect(find.text('Due Jan 8, 2027'), findsOneWidget);
      expect(find.text('Open task'), findsOneWidget);
      expect(find.byType(TwakeLinkPreviewItem), findsNothing);
      expect(previews.calls, isEmpty);
    });
  }

  testWidgets('a done task says so', (tester) async {
    await pumpMessage(tester, link.replaceFirst('DEMO-1', 'DEMO-2'));

    expect(find.text('DEMO-2 · Completed'), findsOneWidget);
    expect(find.textContaining('Due'), findsNothing);
  });

  testWidgets('two tasks of one board take one read', (tester) async {
    await pumpMessage(tester, '$link ${link.replaceFirst('DEMO-1', 'DEMO-2')}');

    expect(find.byType(TaskCard), findsNWidgets(2));
    expect(tasks.reads, ['b1']);
  });

  testWidgets('a board the reader cannot open leaves the message alone', (
    tester,
  ) async {
    tasks.failure = const TasksRequestFailed();

    await pumpMessage(tester, link);

    expect(find.byType(TaskCard), findsNothing);
    expect(find.textContaining('tasks.example.com'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a task that left its board shows no card', (tester) async {
    await pumpMessage(tester, link.replaceFirst('DEMO-1', 'DEMO-9'));

    expect(find.byType(TaskCard), findsNothing);
  });

  testWidgets('without Tasks on the server, reads nothing and still never '
      'previews the link', (tester) async {
    await pumpMessage(tester, link, tasksUrl: null);

    expect(find.byType(TaskCard), findsNothing);
    expect(tasks.reads, isEmpty);
    expect(previews.calls, isEmpty);
  });
}
