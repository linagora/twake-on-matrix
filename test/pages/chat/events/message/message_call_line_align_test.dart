// ignore_for_file: implementation_imports

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:matrix/matrix.dart';
import 'package:matrix/src/models/timeline_chunk.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:twake_chat/config/setting_keys.dart';
import 'package:twake_chat/config/themes.dart';
import 'package:twake_chat/di/global/get_it_initializer.dart';
import 'package:twake_chat/domain/matrix_events/call_event_types.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/chat/events/call_line_bubble.dart';
import 'package:twake_chat/pages/chat/events/message/message.dart';
import 'package:twake_chat/pages/chat/events/message/message_style.dart';
import 'package:twake_chat/utils/manager/upload_manager/upload_manager.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';
import 'package:twake_chat/widgets/theme_builder.dart';
import 'package:visibility_detector/visibility_detector.dart';

import '../../../../fake_client.dart';

class _FakeUploadManager implements UploadManager {
  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class _FakeClient extends Client {
  _FakeClient()
    : super(
        'message-call-line-align-test',
        httpClient: FakeMatrixApi(),
        database: MockDatabase(),
      );

  @override
  String? get userID => '@alice:example.org';
}

class _DirectRoom extends Room {
  _DirectRoom({required super.client}) : super(id: '!dm:example.org');

  @override
  String? get directChatMatrixID => '@bob:example.org';
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final client = _FakeClient();
  final group = Room(id: '!group:example.org', client: client);
  final dm = _DirectRoom(client: client);
  final sentAt = DateTime(2026, 11, 30, 10);

  setUp(() {
    VisibilityDetectorController.instance.updateInterval = Duration.zero;
    getIt.registerSingleton(ResponsiveUtils());
    getIt.registerSingleton<UploadManager>(_FakeUploadManager());
  });

  tearDown(() async {
    await getIt.reset();
  });

  Event text(Room room, String senderId) => Event(
    content: {'body': 'Hello', 'msgtype': MessageTypes.Text},
    type: EventTypes.Message,
    eventId: '\$text-$senderId',
    senderId: senderId,
    originServerTs: sentAt,
    status: EventStatus.synced,
    room: room,
  );

  Event callLine(Room room, String senderId) => Event(
    content: {
      'intent': 'video',
      'started_ts': sentAt.millisecondsSinceEpoch,
      'ended_ts': sentAt.millisecondsSinceEpoch,
    },
    type: CallEventTypes.callLine,
    eventId: '\$call-$senderId',
    senderId: senderId,
    originServerTs: sentAt,
    status: EventStatus.synced,
    room: room,
  );

  Future<void> pumpMessage(
    WidgetTester tester,
    Event event, {
    required String align,
  }) async {
    SharedPreferences.setMockInitialValues({SettingKeys.bubbleAlign: align});
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 900);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        child: ThemeBuilder(
          builder: (context, themeMode, primaryColor) => MaterialApp(
            locale: const Locale('en'),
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
              body: Message(
                event,
                timeline: Timeline(
                  room: event.room,
                  chunk: TimelineChunk(events: [event]),
                ),
                isHoverNotifier: ValueNotifier(null),
                listHorizontalActionMenu: const [],
                listAction: const [],
                maxWidth: 390,
                selectMode: false,
                onAvatarTap: (_) {},
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  Rect bubbleOf(WidgetTester tester, {Finder? within}) => tester.getRect(
    find.descendant(
      of: within ?? find.byType(Message),
      matching: find.byType(MessageBubble),
    ),
  );

  for (final (name, room) in [('group', group), ('direct chat', dm)]) {
    for (final (who, senderId) in [
      ('incoming', '@bob:example.org'),
      ('outgoing', '@alice:example.org'),
    ]) {
      for (final align in ['left', 'ownRight']) {
        testWidgets('in a $name, an $who call line lines up with an $who '
            'message (align: $align)', (tester) async {
          await pumpMessage(tester, text(room, senderId), align: align);
          final message = bubbleOf(tester);

          await pumpMessage(tester, callLine(room, senderId), align: align);
          final call = bubbleOf(tester, within: find.byType(CallLineBubble));

          final alignedEnd = senderId == client.userID && align == 'ownRight';
          if (alignedEnd) {
            expect(call.right, message.right);
          } else {
            expect(call.left, message.left);
          }
        });
      }
    }
  }

  test('a message right after a call line is spaced as after a message', () {
    final bob = text(group, '@bob:example.org');

    expect(
      MessageStyle.messageSpacing(
        false,
        callLine(group, '@bob:example.org'),
        bob,
      ),
      LinagoraSpacing.base / 4,
    );
    expect(
      MessageStyle.messageSpacing(
        false,
        callLine(group, '@alice:example.org'),
        bob,
      ),
      LinagoraSpacing.base,
    );
  });
}
