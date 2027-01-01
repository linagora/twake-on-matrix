import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:twake_chat/config/go_routes/app_routes.dart';
import 'package:twake_chat/domain/model/activity/activity_item.dart';

import 'activity_mentions_test_support.dart';
import 'activity_test_support.dart';

const _salesId = '!sales:example.org';

ActivityItem _missedCall({
  String? eventId,
  bool isVideoCall = false,
  int unreadCount = 0,
}) => ActivityItem(
  kind: ActivityKind.missedCall,
  roomId: _salesId,
  roomName: 'Sales',
  time: 12.today,
  authorName: 'Frank Moore',
  eventId: eventId,
  isVideoCall: isVideoCall,
  unreadCount: unreadCount,
);

Future<void> _pump(WidgetTester tester, ActivityItem call) => pumpActivityPage(
  tester,
  ActivityPageSetup(
    repository: FakeActivityRepository(items: [call]),
    mentions: FakeActivityMentionsRepository(
      mentions: [
        MentionItem(
          roomId: '!design:example.org',
          roomName: 'Design',
          eventId: r'$ask',
          time: 11.today,
          text: '@me can you check?',
        ).item,
      ],
    ),
  ),
);

/// #4159: a missed call is a row of « All », with the icon, the words and the
/// colour it has in the chat; « Mentions » keeps the messages only.
void main() {
  testWidgets('« All » shows who called, the room and the missed call of the '
      'chat', (tester) async {
    await _pump(tester, _missedCall(unreadCount: 1));

    expect(find.text('Frank Moore', findRichText: true), findsOneWidget);
    expect(find.text('Sales'), findsOneWidget);
    expect(find.text('1'), findsOneWidget);
    final icon = tester.widget<Icon>(find.byIcon(Icons.call_missed));
    final words = tester.widget<Text>(find.text('Missed call'));
    final error = TwakeUiColors.of(
      tester.element(find.text('Missed call')),
    ).error.main;
    expect(icon.color, error);
    expect(words.style?.color, error);
  });

  testWidgets('a video call says so', (tester) async {
    await _pump(tester, _missedCall(isVideoCall: true));

    expect(find.text('Missed video call'), findsOneWidget);
  });

  testWidgets('« Mentions » has no missed call', (tester) async {
    await _pump(tester, _missedCall());
    await selectFilter(tester, 'Mentions');

    expect(find.text('Missed call'), findsNothing);
    expect(
      find.textContaining('can you check?', findRichText: true),
      findsOneWidget,
    );
  });

  for (final (eventId, opened) in [
    (r'$line', 'at the line of the call'),
    (null, 'when the chat shows no line'),
  ]) {
    testWidgets('a tap opens the room $opened', (tester) async {
      await _pump(tester, _missedCall(eventId: eventId));

      await tester.tap(find.text('Missed call'));
      await tester.pumpAndSettle();

      final location = RoomRoute(roomid: _salesId, event: eventId).location;
      expect(find.text(openedText(location)), findsOneWidget);
    });
  }
}
