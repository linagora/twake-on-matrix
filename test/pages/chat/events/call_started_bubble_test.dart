import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/chat/events/call_started_bubble.dart';

void main() {
  Future<void> pump(
    WidgetTester tester, {
    required bool isOngoing,
    bool isOwn = false,
    VoidCallback? onJoin,
  }) => tester.pumpWidget(
    MaterialApp(
      theme: ThemeData(extensions: [LinagoraTextThemeExtension.material()]),
      locale: const Locale('en'),
      localizationsDelegates: L10n.localizationsDelegates,
      supportedLocales: L10n.supportedLocales,
      home: Scaffold(
        body: CallStartedBubble(
          title: isOwn ? 'You started a call' : 'Bob started a call',
          isOwn: isOwn,
          isVideo: true,
          isOngoing: isOngoing,
          sentAt: DateTime(2026, 12, 14, 10, 5),
          isAlignedToEnd: isOwn,
          onJoin: onJoin ?? () {},
        ),
      ),
    ),
  );

  testWidgets('Join opens the call', (tester) async {
    var joined = 0;
    await pump(tester, isOngoing: true, onJoin: () => joined++);

    await tester.tap(find.text('Join'));

    expect(joined, 1);
    expect(find.text('10:05'), findsOneWidget);
  });

  testWidgets('the caller reads its own card', (tester) async {
    await pump(tester, isOngoing: true, isOwn: true);

    expect(find.text('You started a call'), findsOneWidget);
    expect(find.byIcon(Icons.call_made), findsOneWidget);
  });

  testWidgets('a call over has no Join', (tester) async {
    await pump(tester, isOngoing: false);

    expect(find.text('Call ended'), findsOneWidget);
    expect(find.text('Join'), findsNothing);
  });
}
