import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:twake_chat/data/tasks/datasources_impl/tasks_source.provider.dart';
import 'package:twake_chat/domain/drive/entities/drive_id_token.dart';
import 'package:twake_chat/domain/drive/entities/drive_session.dart';
import 'package:twake_chat/domain/drive/exceptions/drive_exception.dart';
import 'package:twake_chat/domain/tasks/entities/created_task.dart';
import 'package:twake_chat/domain/tasks/entities/task_board.dart';
import 'package:twake_chat/domain/tasks/entities/task_destination.dart';
import 'package:twake_chat/domain/tasks/entities/task_draft.dart';
import 'package:twake_chat/domain/tasks/exceptions/tasks_exception.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/tasks/create_task_flow.dart';
import 'package:twake_chat/pages/tasks/widgets/create_task_form.dart';
import 'package:twake_chat/pages/tasks/widgets/create_task_notice.dart';
import 'package:twake_chat/providers/drive_session_provider.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';
import 'package:twake_chat/widgets/twake_components/twake_icon_button.dart';
import 'package:twake_chat/widgets/twake_components/twake_toast/twake_toast.dart';

import '../../domain/tasks/fake_tasks_source.dart';
import '../../providers/fake_active_user_id.dart';

class _FakeSession extends DriveSessionNotifier {
  _FakeSession(this.onSignIn);

  final VoidCallback onSignIn;

  @override
  DriveSession? build() => null;

  @override
  Future<DriveSession> renew() async {
    await Future<void>.delayed(const Duration(milliseconds: 50));
    onSignIn();
    return DriveSession(
      idToken: DriveIdToken(value: 'id', expiresAt: DateTime.utc(2027)),
      platformUrl: Uri.parse('https://alice.example'),
    );
  }
}

void main() {
  late FakeTasksSource source;
  late List<CreatedTask> reported;
  late int signIns;
  DriveException? signInFailure;

  setUpAll(() => GetIt.instance.registerSingleton(ResponsiveUtils()));
  tearDownAll(() => GetIt.instance.reset());

  setUp(() {
    reported = [];
    signIns = 0;
    signInFailure = null;
    source = FakeTasksSource()
      ..destinations = const [
        TaskDestination(
          boardId: 'b1',
          name: 'Inbox',
          isInbox: true,
          acceptsTasks: true,
        ),
        TaskDestination(
          boardId: 'b2',
          name: 'Release',
          isInbox: false,
          acceptsTasks: true,
        ),
      ]
      ..board = const TaskBoard(
        id: 'b1',
        sections: [
          TaskSection(id: 's0', name: 'Backlog'),
          TaskSection(id: 's1', name: 'To do', isUnstarted: true),
          TaskSection(id: 's2', name: 'Doing'),
        ],
        tasksByKey: {},
      );
  });

  Future<void> open(
    WidgetTester tester, {
    TaskDraft draft = const TaskDraft(title: 'Demo', description: '> Demo'),
  }) async {
    await tester.pumpWidget(
      ProviderScope(
        retry: (_, _) => null,
        overrides: [
          followFakeActiveUserId(),
          tasksSourceProvider.overrideWithValue(source),
          driveSessionProvider.overrideWith(
            () => _FakeSession(() {
              signIns++;
              final failure = signInFailure;
              if (failure != null) throw failure;
              source.failure = null;
            }),
          ),
        ],
        child: MaterialApp(
          localizationsDelegates: L10n.localizationsDelegates,
          supportedLocales: L10n.supportedLocales,
          initialRoute: '/chat',
          routes: {
            '/': (_) => const Text('home'),
            '/chat': (_) => Scaffold(
              body: Builder(
                builder: (context) => TextButton(
                  onPressed: () => const CreateTaskFlow().run(
                    context,
                    draft: draft,
                    onCreated: reported.add,
                  ),
                  child: const Text('open'),
                ),
              ),
            ),
          },
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  Future<void> create(WidgetTester tester) async {
    await tester.ensureVisible(find.byKey(CreateTaskForm.createKey));
    await tester.tap(find.byKey(CreateTaskForm.createKey));
    await tester.pump();
  }

  Future<void> choose(WidgetTester tester, Key picker, String name) async {
    await tester.tap(find.byKey(picker));
    await tester.pumpAndSettle();
    await tester.tap(find.text(name).last);
    await tester.pumpAndSettle();
  }

  testWidgets('creates the draft in the inbox and offers to open it', (
    tester,
  ) async {
    await open(tester);
    await create(tester);
    await tester.pumpAndSettle();

    expect(source.created, [('b1', 's1', 'Demo')]);
    expect(source.described, [('t1', '> Demo')]);
    expect(reported.single.title, 'Demo');
    expect(find.byType(CreateTaskForm), findsNothing);
    expect(find.text('Task created'), findsOneWidget);
    expect(find.text('Open task'), findsOneWidget);
  });

  testWidgets('creates in the board and section the user chose', (
    tester,
  ) async {
    await open(tester);
    source.board = source.board.copyWith(id: 'b2');
    await choose(tester, CreateTaskForm.boardKey, 'Release');
    await choose(tester, CreateTaskForm.sectionKey, 'Doing');
    await create(tester);
    await tester.pumpAndSettle();
    expect(source.reads, containsAllInOrder(['b1', 'b2']));
    expect(source.created, [('b2', 's2', 'Demo')]);
  });

  testWidgets('needs a title', (tester) async {
    await open(tester, draft: const TaskDraft());
    await create(tester);
    expect(source.created, isEmpty);
    await tester.enterText(find.byKey(CreateTaskForm.titleKey), 'New');
    await tester.pump();
    await create(tester);
    await tester.pumpAndSettle();
    expect(source.created, [('b1', 's1', 'New')]);
    expect(source.described, isEmpty);
  });

  testWidgets('creates once however often Create is tapped', (tester) async {
    source.gate = Completer<void>();
    await open(tester);
    await create(tester);
    await create(tester);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    source.gate?.complete();
    await tester.pumpAndSettle();
    expect(source.created, hasLength(1));
  });

  testWidgets('a failure keeps what was typed and can be tried again', (
    tester,
  ) async {
    await open(tester);
    await tester.enterText(find.byKey(CreateTaskForm.titleKey), 'Kept');
    source.failure = const TasksRequestFailed();
    await create(tester);
    await tester.pumpAndSettle();
    expect(find.text('Kept'), findsOneWidget);
    expect(find.textContaining('could not be created'), findsOneWidget);
    expect(reported, isEmpty);

    source.failure = null;
    await create(tester);
    await tester.pumpAndSettle();
    expect(reported.single.title, 'Kept');
  });

  testWidgets('a board that refuses the task asks for another one', (
    tester,
  ) async {
    await open(tester);
    source.failure = const TasksAccessDenied();
    await create(tester);
    await tester.pumpAndSettle();
    expect(find.textContaining('Choose another one'), findsOneWidget);
  });

  testWidgets('says when the task has no description', (tester) async {
    source.descriptionFailure = const TasksRequestFailed();
    await open(tester);
    await create(tester);
    await tester.pumpAndSettle();
    expect(find.textContaining('description could not be'), findsOneWidget);
    expect(find.text('Open task'), findsOneWidget);
  });

  testWidgets('closing the form creates nothing', (tester) async {
    await open(tester);
    await tester.tap(find.byType(TwakeIconButton));
    await tester.pumpAndSettle();
    expect(source.created, isEmpty);
    expect(reported, isEmpty);
  });

  testWidgets('explains a missing session and connects on demand only', (
    tester,
  ) async {
    source.failure = const TasksSignedOut();
    await open(tester);
    expect(find.textContaining('Connect to your Twake'), findsOneWidget);
    expect(signIns, 0);
    await tester.tap(find.byKey(CreateTaskNotice.actionKey));
    await tester.pumpAndSettle();
    expect(signIns, 1);
    expect(find.text('Demo'), findsOneWidget);
  });

  Future<void> fillForRelease(WidgetTester tester) async {
    source.board = source.board.copyWith(id: 'b2');
    await choose(tester, CreateTaskForm.boardKey, 'Release');
    await choose(tester, CreateTaskForm.sectionKey, 'Doing');
    await tester.enterText(find.byKey(CreateTaskForm.titleKey), 'Kept');
    await tester.enterText(find.byKey(CreateTaskForm.descriptionKey), 'Why');
    await tester.pump();
  }

  Future<void> connect(WidgetTester tester) async {
    await tester.ensureVisible(find.byKey(CreateTaskNotice.actionKey));
    await tester.tap(find.byKey(CreateTaskNotice.actionKey));
    await tester.pump();
    await tester.pumpAndSettle();
  }

  testWidgets('a session that ends before Create keeps the form on Connect', (
    tester,
  ) async {
    await open(tester);
    await fillForRelease(tester);
    source.failure = const TasksSignedOut();
    await create(tester);
    await tester.pumpAndSettle();
    expect(find.textContaining('Connect to your Twake'), findsOneWidget);
    source.created.clear();

    await connect(tester);
    expect(signIns, 1);
    await create(tester);
    await tester.pumpAndSettle();
    expect(source.created, [('b2', 's2', 'Kept')]);
    expect(source.described, [('t1', 'Why')]);
  });

  testWidgets('a session that ends before a board is read offers Connect', (
    tester,
  ) async {
    await open(tester);
    await tester.enterText(find.byKey(CreateTaskForm.titleKey), 'Kept');
    source
      ..board = source.board.copyWith(id: 'b2')
      ..failure = const TasksSignedOut();
    await choose(tester, CreateTaskForm.boardKey, 'Release');
    expect(find.text('Retry'), findsNothing);

    await connect(tester);
    expect(signIns, 1);
    await create(tester);
    await tester.pumpAndSettle();
    expect(source.created, [('b2', 's1', 'Kept')]);
  });

  testWidgets('a sign-in that is given up still offers Connect', (
    tester,
  ) async {
    await open(tester);
    await fillForRelease(tester);
    source.failure = const TasksSignedOut();
    signInFailure = const DriveSignInCancelled();
    await create(tester);
    await tester.pumpAndSettle();
    final shown = tester.widgetList(find.byType(Text)).length;

    await connect(tester);
    expect(signIns, 1);
    expect(tester.widgetList(find.byType(Text)), hasLength(shown));
    expect(find.text('Kept'), findsOneWidget);
    expect(find.byKey(CreateTaskNotice.actionKey), findsOneWidget);
  });

  for (final (failure, message) in const [
    (DriveOffline(), 'Check your connection'),
    (DriveTimedOut(), 'Check your connection'),
    (DriveRateLimited(), 'Too many requests'),
    (DriveSignInFailed(DriveSignInFailure.otherAccount), 'another account'),
    (DriveSignInFailed(DriveSignInFailure.browser), "Couldn't sign in"),
  ]) {
    testWidgets('a sign-in that ends in $message says so', (tester) async {
      source.failure = const TasksSignedOut();
      signInFailure = failure;
      await open(tester);
      await connect(tester);
      expect(find.textContaining(message), findsOneWidget);
      expect(find.byKey(CreateTaskNotice.actionKey), findsOneWidget);

      signInFailure = null;
      await connect(tester);
      expect(find.textContaining(message), findsNothing);
      expect(find.byType(CreateTaskForm), findsOneWidget);
    });
  }

  Future<void> closeForm(WidgetTester tester) async {
    await tester.tap(find.byType(TwakeIconButton));
    await tester.pump();
  }

  testWidgets(
    'a failure after closing is told, and Retry brings the text back',
    (tester) async {
      source.gate = Completer<void>();
      await open(tester);
      await tester.enterText(find.byKey(CreateTaskForm.titleKey), 'Kept');
      await create(tester);
      await closeForm(tester);
      await tester.pumpAndSettle();
      source.failure = const TasksRequestFailed();
      source.gate?.complete();
      await tester.pumpAndSettle();
      expect(find.textContaining('could not be created'), findsOneWidget);

      source.failure = null;
      await tester.tap(find.byKey(TwakeToast.actionKey));
      await tester.pumpAndSettle();
      expect(find.text('Kept'), findsOneWidget);
      expect(source.created, hasLength(1));
    },
  );

  testWidgets('a failure in the open form shows no toast', (tester) async {
    await open(tester);
    source.failure = const TasksRequestFailed();
    await create(tester);
    await tester.pumpAndSettle();
    expect(find.byType(TwakeToast), findsNothing);
  });

  testWidgets('a form reopened meanwhile ignores the first creation', (
    tester,
  ) async {
    source.gate = Completer<void>();
    await open(tester);
    await create(tester);
    await closeForm(tester);
    await tester.pumpAndSettle();
    await tester.tap(find.text('open'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    final title = find.byKey(CreateTaskForm.titleKey);
    expect(tester.widget<TextField>(title).enabled, isTrue);

    source.failure = const TasksRequestFailed();
    source.gate?.complete();
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byType(CreateTaskForm),
        matching: find.textContaining('could not be created'),
      ),
      findsNothing,
    );
  });

  testWidgets('an answer while the form closes leaves the page below', (
    tester,
  ) async {
    source.gate = Completer<void>();
    await open(tester);
    await create(tester);
    await closeForm(tester);
    source.gate?.complete();
    await tester.pump();
    await tester.pumpAndSettle();
    expect(find.byType(CreateTaskForm), findsNothing);
    expect(find.text('open'), findsOneWidget);
    expect(reported, hasLength(1));
  });

  testWidgets('an answer under another page closes the form only', (
    tester,
  ) async {
    source.gate = Completer<void>();
    await open(tester);
    await create(tester);
    final navigator = tester.state<NavigatorState>(find.byType(Navigator));
    unawaited(
      navigator.push(
        MaterialPageRoute<void>(builder: (_) => const Text('call')),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    source.gate?.complete();
    await tester.pumpAndSettle();
    expect(find.text('call'), findsOneWidget);

    navigator.pop();
    await tester.pumpAndSettle();
    expect(find.byType(CreateTaskForm), findsNothing);
  });

  testWidgets('a lost answer says that the task may exist', (tester) async {
    await open(tester);
    source.failure = const TaskMayExist();
    await create(tester);
    await tester.pumpAndSettle();
    expect(find.textContaining('may already exist'), findsOneWidget);
    expect(find.textContaining('could not be created'), findsNothing);
  });

  testWidgets('offers to retry when Tasks cannot be reached', (tester) async {
    source.failure = const TasksRequestFailed();
    await open(tester);
    expect(find.text('Twake Tasks could not be reached'), findsOneWidget);
    source.failure = null;
    await tester.tap(find.byKey(CreateTaskNotice.actionKey));
    await tester.pumpAndSettle();
    expect(source.lists, 2);
    expect(find.byType(CreateTaskForm), findsOneWidget);
  });
}
