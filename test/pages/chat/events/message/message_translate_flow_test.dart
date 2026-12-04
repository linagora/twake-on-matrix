// ignore_for_file: implementation_imports

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/pages/chat/events/message_time.dart';
import 'package:matrix/matrix.dart';
import 'package:matrix/src/models/timeline_chunk.dart';
import 'package:twake_chat/config/themes.dart';
import 'package:twake_chat/di/global/get_it_initializer.dart';
import 'package:twake_chat/domain/drive/entities/drive_config.dart';
import 'package:twake_chat/domain/drive/entities/drive_id_token.dart';
import 'package:twake_chat/domain/drive/entities/drive_session.dart';
import 'package:twake_chat/domain/scribe/entities/scribe_prompt.dart';
import 'package:twake_chat/domain/scribe/entities/scribe_room.dart';
import 'package:twake_chat/domain/scribe/exceptions/scribe_exception.dart';
import 'package:twake_chat/domain/scribe/sources/scribe_source.dart';
import 'package:twake_chat/domain/scribe/usecases/rewrite_draft_usecase.dart';
import 'package:twake_chat/domain/translation/usecases/translate_message_usecase.dart';
import 'package:twake_chat/domain/translation/usecases/translate_message_usecase.provider.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/chat/events/message/message_content_with_timestamp_builder.dart';
import 'package:twake_chat/pages/scribe/providers/scribe_room_provider.dart';
import 'package:twake_chat/providers/drive_config_provider.dart';
import 'package:twake_chat/utils/custom_scroll_behaviour.dart';
import 'package:twake_chat/utils/manager/upload_manager/upload_manager.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';
import 'package:twake_chat/widgets/theme_builder.dart';

import '../../../../fake_client.dart';
import '../../../../providers/fake_active_account.dart';

const _original = 'Bonjour tout le monde';
const _translation = 'Hello everyone';

const _clearRoom = ScribeRoom(
  isEncrypted: false,
  isDirect: false,
  scribeEnabled: false,
);

const _encryptedDirectRoom = ScribeRoom(
  isEncrypted: true,
  isDirect: true,
  scribeEnabled: true,
);

class _FakeUploadManager implements UploadManager {
  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class _FakeClient extends Client {
  _FakeClient()
    : super(
        'message-translate-flow-test',
        httpClient: FakeMatrixApi(),
        database: MockDatabase(),
      );

  @override
  String? get userID => '@alice:example.com';
}

class _ScribeSource implements ScribeSource {
  _ScribeSource(this._answer);

  final Future<String> Function() _answer;

  @override
  Future<String> rewrite({
    required DriveSession session,
    required Future<DriveSession> Function() renewSession,
    required ScribePrompt prompt,
    required String draft,
  }) => _answer();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final client = _FakeClient();
  final room = Room(id: '!room:example.com', client: client);
  final session = DriveSession(
    idToken: DriveIdToken(value: 'id', expiresAt: DateTime.utc(2100)),
    platformUrl: Uri.parse('https://alice.twake.example'),
  );
  const rowWidth = 400.0;

  setUp(() {
    getIt.registerSingleton(ResponsiveUtils());
    getIt.registerSingleton<UploadManager>(_FakeUploadManager());
  });

  tearDown(() async {
    await getIt.reset();
  });

  Event textFromBob() => Event(
    content: {'body': _original, 'msgtype': MessageTypes.Text},
    type: EventTypes.Message,
    eventId: r'$bonjour:example.com',
    senderId: '@bob:example.com',
    originServerTs: DateTime.fromMillisecondsSinceEpoch(1432735824653),
    status: EventStatus.synced,
    room: room,
  );

  TranslateMessageUseCase translateWith(Future<String> Function() answer) =>
      TranslateMessageUseCase(
        rewrite: RewriteDraftUseCase(
          source: _ScribeSource(answer),
          obtainSession: () async => session,
          renewSession: () async => session,
          currentAccount: () => '@alice:example.com',
        ),
      );

  Future<void> pumpBubble(
    WidgetTester tester, {
    required ScribeRoom scribeRoom,
    required Future<String> Function() answer,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(rowWidth, 1200);
    addTearDown(tester.view.reset);

    final isHoverNotifier = ValueNotifier<String?>(null);
    addTearDown(isHoverNotifier.dispose);
    final event = textFromBob();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ...activeAccountOverrides(client),
          driveConfigProvider.overrideWithValue(
            const DriveConfig(
              ssoUrl: 'https://sso.example.com',
              ssoClientId: 'twake-chat',
            ),
          ),
          scribeRoomProvider(
            room.id,
          ).overrideWith((ref) => Stream.value(scribeRoom)),
          translateMessageUseCaseProvider.overrideWithValue(
            translateWith(answer),
          ),
        ],
        child: ThemeBuilder(
          builder: (context, themeMode, primaryColor) => MaterialApp(
            locale: const Locale('en'),
            scrollBehavior: CustomScrollBehavior(),
            localizationsDelegates: const [
              L10n.delegate,
              GlobalMaterialLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
            ],
            supportedLocales: L10n.supportedLocales,
            theme: TwakeThemes.buildTheme(
              context,
              Brightness.light,
              primaryColor,
            ),
            home: Scaffold(
              body: Center(
                child: SizedBox(
                  width: rowWidth,
                  child: MessageContentWithTimestampBuilder(
                    event: event,
                    timeline: Timeline(
                      room: room,
                      chunk: TimelineChunk(events: [event]),
                    ),
                    isHoverNotifier: isHoverNotifier,
                    listHorizontalActionMenu: const [],
                    maxWidth: rowWidth,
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
    await tester.longPress(find.text(_original));
    await tester.pumpAndSettle();
  }

  Future<void> translateIntoEnglish(WidgetTester tester) async {
    await openMenu(tester);
    await tester.tap(find.text('Translate'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('English'));
    await tester.pumpAndSettle();
  }

  testWidgets('Translate shows the translation in the bubble', (tester) async {
    await pumpBubble(
      tester,
      scribeRoom: _clearRoom,
      answer: () async => _translation,
    );

    await translateIntoEnglish(tester);

    final translated = tester.widget<Text>(find.text(_translation));
    expect(translated.style?.fontStyle, FontStyle.italic);
    expect(find.text('Translated by Scribe'), findsOneWidget);
    expect(find.byType(MessageTime).hitTestable(), findsOneWidget);

    await tester.tap(find.text('Show original'));
    await tester.pumpAndSettle();

    expect(find.text(_original), findsOneWidget);
    expect(find.text(_translation), findsNothing);
  });

  testWidgets('A failed translation keeps the original and says why', (
    tester,
  ) async {
    await pumpBubble(
      tester,
      scribeRoom: _clearRoom,
      answer: () async => throw const ScribeRewriteFailed(),
    );

    await translateIntoEnglish(tester);

    expect(
      find.text("Couldn't translate this message. Try again."),
      findsOneWidget,
    );
    expect(find.text(_original), findsOneWidget);
    expect(find.text('Translating…'), findsNothing);
  });

  testWidgets('An encrypted direct room offers no Translate', (tester) async {
    await pumpBubble(
      tester,
      scribeRoom: _encryptedDirectRoom,
      answer: () async => _translation,
    );

    await openMenu(tester);

    expect(find.text('Copy'), findsOneWidget);
    expect(find.text('Translate'), findsNothing);
  });

  testWidgets(
    'An encrypted group says the text leaves the encryption before translating',
    (tester) async {
      await pumpBubble(
        tester,
        scribeRoom: const ScribeRoom(
          isEncrypted: true,
          isDirect: false,
          scribeEnabled: true,
        ),
        answer: () async => _translation,
      );

      await openMenu(tester);
      await tester.tap(find.text('Translate'));
      await tester.pumpAndSettle();

      expect(
        find.textContaining('Sent outside the encryption'),
        findsOneWidget,
      );
    },
  );
}
