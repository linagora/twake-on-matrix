// ignore_for_file: implementation_imports

import 'dart:async';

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
import 'package:twake_chat/domain/saved_messages/exceptions/saved_messages_exception.dart';
import 'package:twake_chat/domain/saved_messages/repositories/saved_messages_repository.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/chat/events/message/message_content_with_timestamp_builder.dart';
import 'package:twake_chat/utils/custom_scroll_behaviour.dart';
import 'package:twake_chat/utils/manager/upload_manager/upload_manager.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';
import 'package:twake_chat/widgets/theme_builder.dart';

import '../../../../fake_client.dart';

const _roomId = '!room:example.org';

class _FakeSavedMessages implements SavedMessagesRepository {
  List<SavedMessageRef> refs = [];

  Exception? updateError;

  Future<void>? answerAfter;

  @override
  Stream<List<SavedMessageRef>> watchSavedMessages() => Stream.value(refs);

  @override
  List<SavedMessageRef> readSavedMessages() => refs;

  @override
  Future<void> updateSavedMessages(SavedMessagesChange change) async {
    await answerAfter;
    final error = updateError;
    if (error != null) throw error;
    refs = change(refs);
  }
}

class _FakeUploadManager implements UploadManager {
  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class _FakeClient extends Client {
  _FakeClient()
    : super(
        'message-save-context-menu-test',
        httpClient: FakeMatrixApi(),
        database: MockDatabase(),
      );

  @override
  String? get userID => '@alice:example.org';
}

Future<void> _saveFailingAfterBubbleLeft(
  WidgetTester tester,
  _FakeSavedMessages saved,
  Future<void> Function() openMenuOnBubble,
) async {
  final answer = Completer<void>();
  saved.answerAfter = answer.future;
  saved.updateError = SaveMessageFailedException(cause: Exception('network'));
  await openMenuOnBubble();

  await tester.tap(find.text('Save'));
  await tester.pump();
  await tester.pumpWidget(const SizedBox.shrink());
  answer.complete();
  await tester.pumpAndSettle();

  expect(find.text('Oops, something went wrong…'), findsNothing);
  expect(tester.takeException(), isNull);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final client = _FakeClient();
  final room = Room(id: _roomId, client: client);
  late _FakeSavedMessages saved;

  setUp(() {
    saved = _FakeSavedMessages();
    getIt.registerSingleton(ResponsiveUtils());
    getIt.registerSingleton<UploadManager>(_FakeUploadManager());
  });

  tearDown(() async {
    await getIt.reset();
  });

  Event textEvent({EventStatus status = EventStatus.synced}) => Event(
    content: {'body': 'Hello', 'msgtype': MessageTypes.Text},
    type: EventTypes.Message,
    eventId: r'$hello',
    senderId: '@alice:example.org',
    originServerTs: DateTime.fromMillisecondsSinceEpoch(1432735824653),
    status: status,
    room: room,
  );

  Future<void> pumpBubble(
    WidgetTester tester,
    Event event, {
    ValueNotifier<bool>? onScreen,
  }) async {
    final shown = onScreen ?? ValueNotifier(true);
    addTearDown(shown.dispose);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(400, 900);
    addTearDown(tester.view.reset);
    final isHoverNotifier = ValueNotifier<String?>(null);
    addTearDown(isHoverNotifier.dispose);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [savedMessagesRepositoryProvider.overrideWithValue(saved)],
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
                child: ValueListenableBuilder(
                  valueListenable: shown,
                  builder: (_, isShown, bubble) =>
                      isShown ? bubble! : const SizedBox.shrink(),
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
                  ),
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

  testWidgets('a sent message not saved offers Save, which saves it', (
    tester,
  ) async {
    await pumpBubble(tester, textEvent());
    await openMenu(tester);

    expect(find.text('Save'), findsOneWidget);
    expect(find.text('Remove from saved'), findsNothing);

    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(saved.refs.map((ref) => (ref.roomId, ref.eventId)), [
      (_roomId, r'$hello'),
    ]);
  });

  testWidgets('a saved message offers Remove from saved, which unsaves it', (
    tester,
  ) async {
    saved.refs = [
      SavedMessageRef(
        roomId: _roomId,
        eventId: r'$hello',
        savedAt: DateTime.utc(2026, 11, 27),
      ),
    ];
    await pumpBubble(tester, textEvent());
    await openMenu(tester);

    expect(find.text('Remove from saved'), findsOneWidget);
    expect(find.text('Save'), findsNothing);

    await tester.tap(find.text('Remove from saved'));
    await tester.pumpAndSettle();

    expect(saved.refs, isEmpty);
  });

  testWidgets('a save that fails tells the user', (tester) async {
    saved.updateError = SaveMessageFailedException(cause: Exception('network'));
    await pumpBubble(tester, textEvent());
    await openMenu(tester);

    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(find.text('Oops, something went wrong…'), findsOneWidget);
    expect(saved.refs, isEmpty);
  });

  testWidgets(
    'a save that fails after the message left the screen tells nothing',
    (tester) => _saveFailingAfterBubbleLeft(tester, saved, () async {
      await pumpBubble(tester, textEvent());
      await openMenu(tester);
    }),
  );

  testWidgets('a message that failed to send offers neither Save nor Remove '
      'from saved', (tester) async {
    await pumpBubble(tester, textEvent(status: EventStatus.error));
    await openMenu(tester);

    expect(find.text('Delete'), findsOneWidget);
    expect(find.text('Save'), findsNothing);
    expect(find.text('Remove from saved'), findsNothing);
  });

  for (final status in [EventStatus.synced, EventStatus.error]) {
    testWidgets('a menu laid out again after its $status message left the '
        'screen does not throw', (tester) async {
      final onScreen = ValueNotifier(true);
      await pumpBubble(tester, textEvent(status: status), onScreen: onScreen);
      await openMenu(tester);

      onScreen.value = false;
      await tester.pump();
      tester.view.physicalSize = const Size(400, 600);
      await tester.pump();

      expect(tester.takeException(), isNull);
    });
  }
}
