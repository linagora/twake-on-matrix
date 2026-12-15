import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
// ignore: implementation_imports
import 'package:matrix/src/models/timeline_chunk.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/chat/events/message_time.dart';
import 'package:twake_chat/pages/chat/seen_by_row.dart';

import '../../fake_client.dart';

class _FakeUser extends Fake implements User {}

void main() async {
  TestWidgetsFlutterBinding.ensureInitialized();
  final client = await getClient();
  final room = Room(id: '!room:example.abc', client: client);

  Widget app(Widget child) => MaterialApp(
    locale: const Locale('en'),
    localizationsDelegates: L10n.localizationsDelegates,
    supportedLocales: L10n.supportedLocales,
    home: Scaffold(body: child),
  );

  Widget row({EventStatus? status, bool seen = false}) => app(
    SeenByRow(
      eventStatus: status,
      getSeenByUsers: seen ? [_FakeUser()] : [],
      timelineOverlayMessage: false,
    ),
  );

  const states = <String, String>{
    'Sending': 'sending',
    'Sent': 'sent',
    'Read': 'read',
    'Failed to send': 'error',
  };

  Widget forState(String state) => switch (state) {
    'sending' => row(status: EventStatus.sending),
    'sent' => row(status: EventStatus.synced),
    'read' => row(status: EventStatus.synced, seen: true),
    _ => row(status: EventStatus.error),
  };

  group('message status indicator', () {
    for (final entry in states.entries) {
      testWidgets('a ${entry.value} message announces "${entry.key}" once', (
        tester,
      ) async {
        final handle = tester.ensureSemantics();
        await tester.pumpWidget(forState(entry.value));

        expect(find.bySemanticsLabel(entry.key), findsOneWidget);
        for (final other in states.keys.where((k) => k != entry.key)) {
          expect(find.bySemanticsLabel(other), findsNothing);
        }
        handle.dispose();
      });
    }

    testWidgets('sent and read use different icons, not only a colour', (
      tester,
    ) async {
      await tester.pumpWidget(forState('sent'));
      final sent = tester.widget<Icon>(find.byType(Icon)).icon;
      await tester.pumpWidget(forState('read'));
      final read = tester.widget<Icon>(find.byType(Icon)).icon;

      expect(sent, isNot(read));
    });

    testWidgets('all four states use four distinct icons', (tester) async {
      final icons = <IconData?>{};
      for (final state in states.values) {
        await tester.pumpWidget(forState(state));
        icons.add(tester.widget<Icon>(find.byType(Icon)).icon);
      }

      expect(icons, hasLength(4));
    });
  });

  testWidgets('a failed message in the timeline announces its state once', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    final event = Event(
      content: {'body': 'Hi', 'msgtype': MessageTypes.Text},
      type: EventTypes.Message,
      eventId: 'txid',
      senderId: client.userID!,
      originServerTs: DateTime(2026, 12, 15),
      status: EventStatus.error,
      room: room,
    );
    await tester.pumpWidget(
      app(
        MessageTime(
          event: event,
          showSeenIcon: true,
          timeline: Timeline(
            room: room,
            chunk: TimelineChunk(events: []),
          ),
          timelineOverlayMessage: false,
          room: room,
        ),
      ),
    );

    expect(find.bySemanticsLabel('Failed to send'), findsOneWidget);
    handle.dispose();
  });
}
