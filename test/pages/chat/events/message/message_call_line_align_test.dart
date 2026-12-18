// ignore_for_file: implementation_imports

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/domain/drive/entities/drive_config.dart';
import 'package:twake_chat/providers/drive_config_provider.dart';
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
import 'package:twake_chat/pages/chat/events/message/display_name_widget.dart';
import 'package:twake_chat/pages/chat/events/message/message.dart';
import 'package:twake_chat/pages/chat/events/message/message_style.dart';
import 'package:twake_chat/utils/manager/upload_manager/upload_manager.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';
import 'package:twake_chat/widgets/avatar/avatar.dart';
import 'package:twake_chat/widgets/swipeable.dart';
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
  final groupRoom = Room(id: '!group:example.org', client: client);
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

  Event text(Room room, String senderId, {String id = ''}) => Event(
    content: {'body': 'Hello', 'msgtype': MessageTypes.Text},
    type: EventTypes.Message,
    eventId: '\$text-$senderId$id',
    senderId: senderId,
    originServerTs: sentAt,
    status: EventStatus.synced,
    room: room,
  );

  Event callLine(Room room, String senderId, {String id = ''}) => Event(
    content: {
      'intent': 'video',
      'started_ts': sentAt.millisecondsSinceEpoch,
      'ended_ts': sentAt.millisecondsSinceEpoch,
    },
    type: CallEventTypes.callLine,
    eventId: '\$call-$senderId$id',
    senderId: senderId,
    originServerTs: sentAt,
    status: EventStatus.synced,
    room: room,
  );

  /// [newestFirst] as the timeline lists them, each with its neighbours.
  Future<void> pumpEvents(
    WidgetTester tester,
    List<Event> newestFirst, {
    String align = 'left',
    bool selectMode = false,
    bool selected = false,
    OnSwipe? onSwipe,
    OnHover? onHover,
  }) async {
    SharedPreferences.setMockInitialValues({SettingKeys.bubbleAlign: align});
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 900);
    addTearDown(tester.view.reset);
    final room = newestFirst.first.room;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          driveConfigProvider.overrideWithValue(
            const DriveConfig(ssoUrl: '', ssoClientId: ''),
          ),
        ],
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
              body: Column(
                children: [
                  for (final (i, event) in newestFirst.indexed)
                    Message(
                      event,
                      key: ValueKey(event.eventId),
                      previousEvent: i > 0 ? newestFirst[i - 1] : null,
                      nextEvent: i + 1 < newestFirst.length
                          ? newestFirst[i + 1]
                          : null,
                      timeline: Timeline(
                        room: room,
                        chunk: TimelineChunk(events: newestFirst),
                      ),
                      isHoverNotifier: ValueNotifier(null),
                      listHorizontalActionMenu: const [],
                      listAction: const [],
                      maxWidth: 390,
                      selectMode: selectMode,
                      selected: selected,
                      onSelect: (_) {},
                      onSwipe: onSwipe,
                      onHover: onHover,
                      onAvatarTap: (_) {},
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  Future<void> pumpMessage(
    WidgetTester tester,
    Event event, {
    required String align,
  }) => pumpEvents(tester, [event], align: align);

  Rect bubbleOf(WidgetTester tester, {Finder? within}) => tester.getRect(
    find.descendant(
      of: within ?? find.byType(Message),
      matching: find.byType(MessageBubble),
    ),
  );

  for (final (name, room) in [('group', groupRoom), ('direct chat', dm)]) {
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
    final bob = text(groupRoom, '@bob:example.org');

    expect(
      MessageStyle.messageSpacing(
        false,
        callLine(groupRoom, '@bob:example.org'),
        bob,
      ),
      LinagoraSpacing.base / 4,
    );
    expect(
      MessageStyle.messageSpacing(
        false,
        callLine(groupRoom, '@alice:example.org'),
        bob,
      ),
      LinagoraSpacing.base,
    );
  });

  testWidgets('in a group, a call line takes the avatar of its sender as a '
      'message would, and the message after it keeps the name', (tester) async {
    Future<({List<bool> avatars, List<bool> names})> shown(
      List<Event> events,
    ) async {
      await pumpEvents(tester, events);
      List<bool> has(Type type) => [
        for (final event in events)
          find
              .descendant(
                of: find.byKey(ValueKey(event.eventId)),
                matching: find.byType(type),
              )
              .evaluate()
              .isNotEmpty,
      ];
      return (avatars: has(Avatar), names: has(DisplayNameWidget));
    }

    List<Event> timeline(Event middle) => [
      text(groupRoom, '@charlie:example.org', id: '4'),
      text(groupRoom, '@bob:example.org', id: '3'),
      middle,
      text(groupRoom, '@bob:example.org', id: '1'),
      text(groupRoom, '@charlie:example.org', id: '0'),
    ];

    final withMessage = await shown(
      timeline(text(groupRoom, '@bob:example.org', id: '2')),
    );
    final withCallLine = await shown(
      timeline(callLine(groupRoom, '@bob:example.org', id: '2')),
    );

    expect(withMessage.avatars, [true, true, false, false, true]);
    expect(withCallLine.avatars, withMessage.avatars);
    expect(withMessage.names, [true, false, false, true, true]);
    expect(withCallLine.names, [true, true, false, true, true]);
  });

  group('a call line has nothing to act on', () {
    Event bobCall() => callLine(groupRoom, '@bob:example.org');

    testWidgets('no selection circle in selection mode', (tester) async {
      await pumpEvents(tester, [bobCall()], selectMode: true);

      expect(find.byIcon(Icons.circle_outlined), findsNothing);
    });

    testWidgets('never drawn as selected', (tester) async {
      await pumpEvents(tester, [bobCall()], selectMode: true, selected: true);

      expect(
        find.byWidgetPredicate(
          (widget) =>
              widget is ColoredBox &&
              widget.color == LinagoraSysColors.material().secondaryContainer,
        ),
        findsNothing,
      );
    });

    testWidgets('no swipe to reply', (tester) async {
      await pumpEvents(tester, [bobCall()], onSwipe: (_) {});

      expect(find.byType(Swipeable), findsNothing);
    });

    testWidgets('no hover menu', (tester) async {
      final hovered = <bool>[];
      await pumpEvents(tester, [
        bobCall(),
      ], onHover: (hover, _) => hovered.add(hover));

      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      addTearDown(mouse.removePointer);
      await mouse.addPointer(location: Offset.zero);
      await mouse.moveTo(tester.getCenter(find.byType(MessageBubble)));
      await tester.pump();

      expect(hovered, isEmpty);
    });
  });
}
