// ignore_for_file: implementation_imports

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:matrix/src/models/timeline_chunk.dart';
import 'package:twake_chat/config/themes.dart';
import 'package:twake_chat/di/global/get_it_initializer.dart';
import 'package:twake_chat/domain/drive/entities/drive_config.dart';
import 'package:twake_chat/domain/scribe/entities/scribe_room.dart';
import 'package:twake_chat/domain/translation/entities/translatable_message.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/chat/events/message/message.dart';
import 'package:twake_chat/pages/scribe/providers/scribe_room_provider.dart';
import 'package:twake_chat/pages/translation/auto_translations_controller.dart';
import 'package:twake_chat/pages/translation/states/auto_translations_state.dart';
import 'package:twake_chat/providers/drive_config_provider.dart';
import 'package:twake_chat/utils/custom_scroll_behaviour.dart';
import 'package:twake_chat/utils/manager/upload_manager/upload_manager.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';
import 'package:twake_chat/widgets/theme_builder.dart';
import 'package:visibility_detector/visibility_detector.dart';

import '../../../../fake_client.dart';

const _text = 'Are you coming with us tonight or not?';

const _clearRoom = ScribeRoom(
  isEncrypted: false,
  isDirect: false,
  scribeEnabled: false,
);

class _FakeUploadManager implements UploadManager {
  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class _FakeClient extends Client {
  _FakeClient()
    : super(
        'message-auto-translate-trigger-test',
        httpClient: FakeMatrixApi(),
        database: MockDatabase(),
      );

  @override
  String? get userID => '@alice:example.com';
}

class _RecordingAutoTranslations extends AutoTranslationsController {
  final visibleRooms = <ScribeRoom>[];

  final visibleMessages = <TranslatableMessage>[];

  @override
  AutoTranslationsState build() => const AutoTranslationsState();

  @override
  void onVisible({
    required ScribeRoom room,
    required TranslatableMessage message,
  }) {
    visibleRooms.add(room);
    visibleMessages.add(message);
  }

  void forget() {
    visibleRooms.clear();
    visibleMessages.clear();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final client = _FakeClient();
  final room = Room(id: '!room:example.com', client: client);
  const rowWidth = 400.0;
  late _RecordingAutoTranslations autoTranslations;

  setUp(() {
    VisibilityDetectorController.instance.updateInterval = Duration.zero;
    getIt.registerSingleton(ResponsiveUtils());
    getIt.registerSingleton<UploadManager>(_FakeUploadManager());
    autoTranslations = _RecordingAutoTranslations();
  });

  tearDown(() async {
    await getIt.reset();
  });

  final event = Event(
    content: {'body': _text, 'msgtype': MessageTypes.Text},
    type: EventTypes.Message,
    eventId: r'$coming:example.com',
    senderId: '@bob:example.com',
    originServerTs: DateTime.fromMillisecondsSinceEpoch(1432735824653),
    status: EventStatus.synced,
    room: room,
  );

  var scribeRoomBuilds = 0;

  setUp(() => scribeRoomBuilds = 0);

  Future<void> pumpMessage(
    WidgetTester tester, {
    DriveConfig driveConfig = const DriveConfig(
      ssoUrl: 'https://sso.example.com',
      ssoClientId: 'twake-chat',
    ),
    Stream<ScribeRoom>? scribeRoom,
  }) async {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(rowWidth, 1200);
    addTearDown(tester.view.reset);
    final isHoverNotifier = ValueNotifier<String?>(null);
    addTearDown(isHoverNotifier.dispose);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          driveConfigProvider.overrideWithValue(driveConfig),
          scribeRoomProvider(room.id).overrideWith((ref) {
            scribeRoomBuilds++;
            return scribeRoom ?? Stream.value(_clearRoom);
          }),
          autoTranslationsControllerProvider.overrideWith(
            () => autoTranslations,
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
              body: SizedBox(
                width: rowWidth,
                child: Message(
                  event,
                  timeline: Timeline(
                    room: room,
                    chunk: TimelineChunk(events: [event]),
                  ),
                  isHoverNotifier: isHoverNotifier,
                  listHorizontalActionMenu: const [],
                  listAction: const [],
                  maxWidth: rowWidth,
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    autoTranslations.forget();
  }

  void showFraction(WidgetTester tester, double fraction) {
    final detector = tester.widget<VisibilityDetector>(
      find.byKey(Key('visibility_${event.eventId}')),
    );
    detector.onVisibilityChanged!(
      VisibilityInfo(
        key: detector.key!,
        size: const Size(100, 100),
        visibleBounds: Rect.fromLTWH(0, 0, 100, 100 * fraction),
      ),
    );
  }

  testWidgets('a message more than half visible while resumed asks once', (
    tester,
  ) async {
    await pumpMessage(tester);

    showFraction(tester, 0.6);

    expect(autoTranslations.visibleRooms, [_clearRoom]);
    expect(autoTranslations.visibleMessages.single.eventId, event.eventId);
    expect(autoTranslations.visibleMessages.single.text, _text);
  });

  testWidgets('a message visible before its room loads asks once it loads', (
    tester,
  ) async {
    final rooms = StreamController<ScribeRoom>();
    addTearDown(rooms.close);
    await pumpMessage(tester, scribeRoom: rooms.stream);

    showFraction(tester, 0.6);
    expect(autoTranslations.visibleMessages, isEmpty);
    rooms.add(_clearRoom);
    await tester.pump();

    expect(autoTranslations.visibleRooms, [_clearRoom]);
    expect(autoTranslations.visibleMessages.single.eventId, event.eventId);
  });

  testWidgets('a message gone from view before its room loads asks nothing', (
    tester,
  ) async {
    final rooms = StreamController<ScribeRoom>();
    addTearDown(rooms.close);
    await pumpMessage(tester, scribeRoom: rooms.stream);

    showFraction(tester, 0.6);
    showFraction(tester, 0.3);
    rooms.add(_clearRoom);
    await tester.pump();

    expect(autoTranslations.visibleMessages, isEmpty);
  });

  testWidgets('a message visible while the app is paused asks nothing', (
    tester,
  ) async {
    await pumpMessage(tester);
    addTearDown(
      () => tester.binding.handleAppLifecycleStateChanged(
        AppLifecycleState.resumed,
      ),
    );
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);

    showFraction(tester, 0.6);

    expect(autoTranslations.visibleMessages, isEmpty);
  });

  testWidgets('a message less than half visible asks nothing', (tester) async {
    await pumpMessage(tester);

    showFraction(tester, 0.3);

    expect(autoTranslations.visibleMessages, isEmpty);
  });

  testWidgets('without a workplace configured nothing is asked nor watched', (
    tester,
  ) async {
    await pumpMessage(
      tester,
      driveConfig: const DriveConfig(ssoUrl: '', ssoClientId: ''),
    );

    showFraction(tester, 0.6);

    expect(autoTranslations.visibleMessages, isEmpty);
    expect(scribeRoomBuilds, 0);
  });
}
