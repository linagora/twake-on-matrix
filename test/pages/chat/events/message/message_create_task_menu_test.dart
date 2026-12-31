// ignore_for_file: implementation_imports

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:matrix/src/models/timeline_chunk.dart';
import 'package:twake_chat/config/themes.dart';
import 'package:twake_chat/data/saved_messages/repositories/saved_messages_repository.provider.dart';
import 'package:twake_chat/di/global/get_it_initializer.dart';
import 'package:twake_chat/domain/saved_messages/entities/saved_message_ref.dart';
import 'package:twake_chat/domain/saved_messages/repositories/saved_messages_repository.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/chat/events/message/message_content_with_timestamp_builder.dart';
import 'package:twake_chat/providers/can_create_tasks_provider.dart';
import 'package:twake_chat/utils/custom_scroll_behaviour.dart';
import 'package:twake_chat/utils/manager/upload_manager/upload_manager.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';
import 'package:twake_chat/widgets/theme_builder.dart';

import '../../../../fake_client.dart';

const _roomId = '!room:example.org';

class _NoSavedMessages implements SavedMessagesRepository {
  @override
  Stream<List<SavedMessageRef>> watchSavedMessages() => Stream.value(const []);

  @override
  List<SavedMessageRef> readSavedMessages() => const [];

  @override
  Future<void> updateSavedMessages(SavedMessagesChange change) async {}
}

class _FakeUploadManager implements UploadManager {
  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class _FakeClient extends Client {
  _FakeClient()
    : super(
        'message-create-task-menu-test',
        httpClient: FakeMatrixApi(),
        database: MockDatabase(),
      );

  @override
  String? get userID => '@alice:example.org';
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final client = _FakeClient();
  final room = Room(id: _roomId, client: client);
  late List<String> asked;

  setUp(() {
    asked = [];
    getIt.registerSingleton(ResponsiveUtils());
    getIt.registerSingleton<UploadManager>(_FakeUploadManager());
  });

  tearDown(() async {
    await getIt.reset();
  });

  Event textEvent({String type = MessageTypes.Text}) => Event(
    content: {'body': 'Hello', 'msgtype': type},
    type: EventTypes.Message,
    eventId: r'$hello',
    senderId: '@alice:example.org',
    originServerTs: DateTime.fromMillisecondsSinceEpoch(1432735824653),
    status: EventStatus.synced,
    room: room,
  );

  Future<void> pumpBubble(
    WidgetTester tester,
    Event event, {
    bool canCreateTasks = true,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(400, 900);
    addTearDown(tester.view.reset);
    final isHoverNotifier = ValueNotifier<String?>(null);
    addTearDown(isHoverNotifier.dispose);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          savedMessagesRepositoryProvider.overrideWithValue(_NoSavedMessages()),
          canCreateTasksProvider.overrideWithValue(canCreateTasks),
        ],
        child: ThemeBuilder(
          builder: (context, themeMode) => MaterialApp(
            locale: const Locale('en'),
            scrollBehavior: CustomScrollBehavior(),
            localizationsDelegates: const [
              L10n.delegate,
              GlobalMaterialLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
            ],
            supportedLocales: L10n.supportedLocales,
            theme: TwakeThemes.buildTheme(context, Brightness.light),
            home: Scaffold(
              body: Align(
                alignment: Alignment.bottomRight,
                child: MessageContentWithTimestampBuilder(
                  event: event,
                  timeline: Timeline(
                    room: room,
                    chunk: TimelineChunk(events: [event]),
                  ),
                  isHoverNotifier: isHoverNotifier,
                  listHorizontalActionMenu: const [],
                  maxWidth: 400,
                  listActions: const [],
                  selectMode: false,
                  onCreateTask: (event) => asked.add(event.eventId),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> openMenu(WidgetTester tester) async {
    await tester.longPress(find.byType(MessageContentWithTimestampBuilder));
    await tester.pumpAndSettle();
    final more = find.text('More');
    if (more.evaluate().isEmpty) return;
    await tester.tap(more);
    await tester.pumpAndSettle();
  }

  testWidgets('a long press offers Create a task for that message', (
    tester,
  ) async {
    await pumpBubble(tester, textEvent());
    await openMenu(tester);

    await tester.tap(find.text('Create a task'));
    await tester.pumpAndSettle();

    expect(asked, [r'$hello']);
  });

  testWidgets('without Twake Tasks a long press offers no task', (
    tester,
  ) async {
    await pumpBubble(tester, textEvent(), canCreateTasks: false);
    await openMenu(tester);

    expect(find.text('Select'), findsOneWidget);
    expect(find.text('Create a task'), findsNothing);
  });

  testWidgets('a notice offers no task', (tester) async {
    await pumpBubble(tester, textEvent(type: MessageTypes.Notice));
    await openMenu(tester);

    expect(find.text('Select'), findsOneWidget);
    expect(find.text('Create a task'), findsNothing);
  });
}
