import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:matrix/matrix.dart';
// ignore: implementation_imports — TimelineChunk is not yet exported publicly
import 'package:matrix/src/models/timeline_chunk.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:twake_chat/di/global/get_it_initializer.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/call/providers/call_ongoing_provider.dart';
import 'package:twake_chat/pages/chat/events/call_started_bubble.dart';
import 'package:twake_chat/pages/chat/events/message/message.dart';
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

  Future<void> pump(
    WidgetTester tester,
    Event event, {
    required bool isOngoing,
    List<Event> newer = const [],
  }) => tester.pumpWidget(
    ProviderScope(
      overrides: [callOngoingProvider(room.id).overrideWithValue(isOngoing)],
      child: MaterialApp(
        theme: ThemeData(extensions: [LinagoraTextThemeExtension.material()]),
        locale: const Locale('en'),
        localizationsDelegates: L10n.localizationsDelegates,
        supportedLocales: L10n.supportedLocales,
        home: Scaffold(
          body: Message(
            event,
            timeline: Timeline(
              room: room,
              chunk: TimelineChunk(events: [...newer, event]),
            ),
            isHoverNotifier: ValueNotifier(null),
            listHorizontalActionMenu: const [],
            listAction: const [],
            maxWidth: 400,
          ),
        ),
      ),
    ),
  );

  testWidgets('a call that goes on offers to join it', (tester) async {
    await pump(tester, notification(r'$call'), isOngoing: true);

    expect(find.byType(CallStartedBubble), findsOneWidget);
    expect(find.text('Bob started a call'), findsOneWidget);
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
