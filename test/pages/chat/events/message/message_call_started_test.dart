import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:matrix/matrix.dart';
// ignore: implementation_imports — TimelineChunk is not yet exported publicly
import 'package:matrix/src/models/timeline_chunk.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:twake_chat/di/global/get_it_initializer.dart';
import 'package:twake_chat/domain/matrix_events/call_event_types.dart';
import 'package:twake_chat/domain/model/homeserver_summary.dart';
import 'package:twake_chat/domain/model/rtc_focus.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/call/providers/call_ongoing_provider.dart';
import 'package:twake_chat/pages/chat/events/call_started_bubble.dart';
import 'package:twake_chat/pages/chat/events/message/message.dart';
import 'package:twake_chat/providers/login_homeserver_summary_provider.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';
import 'package:visibility_detector/visibility_detector.dart';

import '../../../../fake_client.dart';

void main() {
  late Room room;

  setUpAll(() async {
    room = Room(id: '!room:example.org', client: await getClient());
    room.setState(
      StrippedStateEvent(
        type: EventTypes.RoomMember,
        content: {'membership': 'join', 'displayname': 'Bob'},
        senderId: '@bob:example.org',
        stateKey: '@bob:example.org',
      ),
    );
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    VisibilityDetectorController.instance.updateInterval = Duration.zero;
    getIt.registerSingleton<ResponsiveUtils>(ResponsiveUtils());
  });
  tearDown(getIt.reset);

  Event notification(String eventId, {String kind = 'notification'}) => Event(
    content: {
      'notification_type': kind,
      'sender_ts': 1000,
      'm.mentions': {'room': true},
      'm.call.intent': 'video',
    },
    type: RtcNotificationContent.eventType,
    eventId: eventId,
    senderId: '@bob:example.org',
    originServerTs: DateTime(2026, 12, 14, 10, 5),
    room: room,
  );

  void callMemberNeeds(int powerLevel) => room.setState(
    StrippedStateEvent(
      type: EventTypes.RoomPowerLevels,
      content: {
        'events': {CallEventTypes.callMember: powerLevel},
      },
      senderId: '@bob:example.org',
      stateKey: '',
    ),
  );

  HomeserverSummary summaryOf({required bool withTokenService}) =>
      HomeserverSummary(
        discoveryInformation: DiscoveryInformation(
          mHomeserver: HomeserverInformation(
            baseUrl: Uri.parse('https://matrix.example.com'),
          ),
          additionalProperties: {
            RtcFocus.rtcFociKey: [
              {
                'type': RtcFocus.liveKitType,
                'livekit_base_url': 'https://meet.example.com/',
                if (withTokenService)
                  'livekit_service_url': 'https://rtc.example.com',
              },
            ],
          },
        ),
        versions: GetVersionsResponse(versions: ['v1.11']),
        loginFlows: [],
      );

  Future<ProviderContainer> pump(
    WidgetTester tester,
    Event event, {
    required bool isOngoing,
    List<Event> newer = const [],
    bool withTokenService = true,
    int callMemberPowerLevel = 0,
    bool liveWindow = true,
    Timeline? timeline,
    ProviderContainer? reuse,
  }) async {
    callMemberNeeds(callMemberPowerLevel);
    final container =
        reuse ??
        ProviderContainer.test(
          retry: (_, _) => null,
          overrides: [
            callOngoingProvider(room.id).overrideWithValue(isOngoing),
          ],
        );
    container
        .read(loginHomeserverSummaryProvider.notifier)
        .set(summaryOf(withTokenService: withTokenService));
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: ThemeData(extensions: [LinagoraTextThemeExtension.material()]),
          locale: const Locale('en'),
          localizationsDelegates: L10n.localizationsDelegates,
          supportedLocales: L10n.supportedLocales,
          home: Scaffold(
            body: Message(
              event,
              timeline:
                  timeline ??
                  (Timeline(
                    room: room,
                    chunk: TimelineChunk(events: [...newer, event]),
                  )..allowNewEvent = liveWindow),
              isHoverNotifier: ValueNotifier(null),
              listHorizontalActionMenu: const [],
              listAction: const [],
              maxWidth: 400,
            ),
          ),
        ),
      ),
    );
    return container;
  }

  testWidgets('a call that goes on offers to join it', (tester) async {
    await pump(tester, notification(r'$call'), isOngoing: true);

    expect(find.byType(CallStartedBubble), findsOneWidget);
    expect(find.text('Bob started a call'), findsOneWidget);
    expect(find.text('Ongoing'), findsOneWidget);
    expect(find.byKey(const Key('call-started-join')), findsOneWidget);
  });

  testWidgets('a member who may not write the call membership only sees '
      'that it goes on', (tester) async {
    await pump(
      tester,
      notification(r'$call'),
      isOngoing: true,
      callMemberPowerLevel: 50,
    );

    expect(find.text('Ongoing'), findsOneWidget);
    expect(find.byKey(const Key('call-started-join')), findsNothing);
  });

  testWidgets('without a call token service, a call that goes on has '
      'nothing to join', (tester) async {
    await pump(
      tester,
      notification(r'$call'),
      isOngoing: true,
      withTokenService: false,
    );

    expect(find.text('Ongoing'), findsOneWidget);
    expect(find.byKey(const Key('call-started-join')), findsNothing);
  });

  testWidgets('in history opened on an older message, the newest call '
      'shown may be over', (tester) async {
    await pump(
      tester,
      notification(r'$older'),
      isOngoing: true,
      liveWindow: false,
    );

    expect(find.text('Call ended'), findsOneWidget);
    expect(find.byKey(const Key('call-started-join')), findsNothing);
  });

  testWidgets('back at the live end, the newest call offers to join it '
      'again', (tester) async {
    final call = notification(r'$call');
    final timeline = Timeline(
      room: room,
      chunk: TimelineChunk(events: [call]),
    )..allowNewEvent = false;
    final container = await pump(
      tester,
      call,
      isOngoing: true,
      timeline: timeline,
    );
    expect(find.byKey(const Key('call-started-join')), findsNothing);

    timeline.allowNewEvent = true;
    await pump(
      tester,
      call,
      isOngoing: true,
      timeline: timeline,
      reuse: container,
    );

    expect(find.text('Ongoing'), findsOneWidget);
    expect(find.byKey(const Key('call-started-join')), findsOneWidget);
  });

  testWidgets('a call over says so, with nothing to join', (tester) async {
    await pump(tester, notification(r'$call'), isOngoing: false);

    expect(find.text('Bob started a call'), findsOneWidget);
    expect(find.text('Call ended'), findsOneWidget);
    expect(find.byKey(const Key('call-started-join')), findsNothing);
  });

  testWidgets('an older call is over once a newer one started', (tester) async {
    final newer = notification(r'$newer', kind: 'ring');
    await pump(
      tester,
      notification(r'$older'),
      isOngoing: true,
      newer: [newer],
    );

    expect(find.text('Call ended'), findsOneWidget);
    expect(find.byKey(const Key('call-started-join')), findsNothing);
  });
}
