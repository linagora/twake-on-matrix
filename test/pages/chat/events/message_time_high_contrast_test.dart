import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
// ignore: implementation_imports
import 'package:matrix/src/models/timeline_chunk.dart';
import 'package:twake_chat/pages/chat/events/message_time.dart';

import '../../../fake_client.dart';
import '../../../utils/wcag_contrast.dart';
import '../../../widgets/high_contrast/high_contrast_app.dart';
import '../../../widgets/high_contrast/high_contrast_cues_app.dart';

/// The time and the read mark of an own message, over its photo.
Future<void> main() async {
  TestWidgetsFlutterBinding.ensureInitialized();
  HighContrastApp.registerResponsive();
  final room = Room(id: '!room:example.abc', client: await getClient());
  final time = MessageTime(
    event: Event(
      content: {'body': 'photo.png', 'msgtype': MessageTypes.Image},
      type: EventTypes.Message,
      eventId: '\$photo',
      senderId: '@alice:example.abc',
      originServerTs: DateTime(2026),
      room: room,
    ),
    showSeenIcon: true,
    timeline: Timeline(
      room: room,
      chunk: TimelineChunk(events: []),
    ),
    timelineOverlayMessage: true,
    room: room,
  );

  (Color text, Color icon, Color under) colorsOf(WidgetTester tester) {
    final box = tester.widget<Container>(
      find
          .descendant(
            of: find.byType(MessageTime),
            matching: find.byType(Container),
          )
          .first,
    );
    return (
      tester.widget<Text>(find.text('00:00')).style!.color!,
      tester.widget<Icon>(find.byIcon(Icons.done_all)).color!,
      (box.decoration! as BoxDecoration).color!,
    );
  }

  for (final brightness in Brightness.values) {
    testWidgets('reads on any photo in the ${brightness.name} high contrast', (
      tester,
    ) async {
      await CuesApp(tester).pump(CuesLook(brightness), time);
      final (text, icon, under) = colorsOf(tester);

      expect(under.a, 1, reason: 'the photo does not show through');
      expect(WcagContrast.ratio(text, under), greaterThanOrEqualTo(4.5));
      expect(WcagContrast.ratio(icon, under), greaterThanOrEqualTo(3));
    });

    testWidgets('is white on a light veil otherwise, ${brightness.name}', (
      tester,
    ) async {
      await CuesApp(
        tester,
      ).pump(CuesLook(brightness, highContrast: false), time);
      final (text, icon, under) = colorsOf(tester);

      expect((text, icon), (Colors.white, Colors.white));
      expect(under, Colors.black.withValues(alpha: 0.16));
    });
  }
}
