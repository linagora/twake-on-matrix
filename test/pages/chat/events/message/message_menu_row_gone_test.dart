// ignore_for_file: implementation_imports

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/data/saved_messages/repositories/saved_messages_repository.provider.dart';
import 'package:twake_chat/domain/drive/entities/drive_config.dart';
import 'package:twake_chat/domain/saved_messages/entities/saved_message_ref.dart';
import 'package:twake_chat/domain/saved_messages/repositories/saved_messages_repository.dart';
import 'package:twake_chat/providers/drive_config_provider.dart';
import 'package:matrix/matrix.dart';
import 'package:matrix/src/models/timeline_chunk.dart';
import 'package:twake_chat/config/themes.dart';
import 'package:twake_chat/di/global/get_it_initializer.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/chat/events/message/message_content_with_timestamp_builder.dart';
import 'package:twake_chat/pages/chat/events/message/message_reaction_dialog.dart';
import 'package:twake_chat/utils/custom_scroll_behaviour.dart';
import 'package:twake_chat/utils/manager/upload_manager/upload_manager.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';
import 'package:twake_chat/widgets/theme_builder.dart';

import '../../../../fake_client.dart';

class _FakeUploadManager implements UploadManager {
  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class _NoSavedMessages extends Fake implements SavedMessagesRepository {
  @override
  List<SavedMessageRef> readSavedMessages() => const [];
}

class _FakeClient extends Client {
  _FakeClient()
    : super(
        'message-menu-row-gone-test',
        httpClient: FakeMatrixApi(),
        database: MockDatabase(),
      );

  @override
  String? get userID => '@alice:example.org';
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final client = _FakeClient();
  final room = Room(id: '!room:example.org', client: client);
  const rowWidth = 400.0;

  setUp(() {
    getIt.registerSingleton(ResponsiveUtils());
    getIt.registerSingleton<UploadManager>(_FakeUploadManager());
  });

  tearDown(() async {
    await getIt.reset();
  });

  Event textEvent({required String senderId}) => Event(
    content: {'body': 'Hi', 'msgtype': MessageTypes.Text},
    type: EventTypes.Message,
    eventId: r'$short:example.org',
    senderId: senderId,
    originServerTs: DateTime.fromMillisecondsSinceEpoch(1432735824653),
    status: EventStatus.synced,
    room: room,
  );

  testWidgets('the open menu survives its row leaving the list', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(rowWidth, 900);
    addTearDown(tester.view.reset);
    final isHoverNotifier = ValueNotifier<String?>(null);
    final showsRow = ValueNotifier(true);
    addTearDown(isHoverNotifier.dispose);
    addTearDown(showsRow.dispose);
    final event = textEvent(senderId: '@bob:example.org');

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          driveConfigProvider.overrideWithValue(
            const DriveConfig(ssoUrl: '', ssoClientId: ''),
          ),
          savedMessagesRepositoryProvider.overrideWithValue(_NoSavedMessages()),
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
              body: Center(
                child: SizedBox(
                  width: rowWidth,
                  child: ValueListenableBuilder(
                    valueListenable: showsRow,
                    builder: (context, shows, _) => !shows
                        ? const SizedBox()
                        : MessageContentWithTimestampBuilder(
                            event: event,
                            timeline: Timeline(
                              room: room,
                              chunk: TimelineChunk(events: [event]),
                            ),
                            isHoverNotifier: isHoverNotifier,
                            listHorizontalActionMenu: const [],
                            maxWidth: rowWidth,
                            listActions: const [],
                          ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.longPress(find.text('Hi'));
    await tester.pumpAndSettle();
    expect(find.byType(MessageReactionDialog), findsOneWidget);
    expect(find.text('Copy'), findsOneWidget);

    showsRow.value = false;
    await tester.pumpAndSettle();
    tester.view.physicalSize = const Size(rowWidth, 700);
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.byType(MessageContentWithTimestampBuilder), findsNothing);
    expect(find.text('Copy'), findsOneWidget);
  });
}
