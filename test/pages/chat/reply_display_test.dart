import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/chat/chat.dart';
import 'package:twake_chat/pages/chat/reply_display.dart';

import '../../fake_client.dart';

/// A chat whose timeline is gone: the room reloads, or the user logged out.
class _ChatWithoutTimeline extends Fake implements ChatController {
  @override
  final replyEventNotifier = ValueNotifier<Event?>(null);

  @override
  Timeline? get timeline => null;

  @override
  String toString({DiagnosticLevel minLevel = DiagnosticLevel.info}) =>
      '_ChatWithoutTimeline';
}

void main() {
  testWidgets('a reply is being written while the timeline is gone: the '
      'banner builds without error and offers to close', (tester) async {
    final room = Room(
      id: '!room:example.org',
      client: Client('reply-display-test', database: MockDatabase()),
    );
    final controller = _ChatWithoutTimeline()
      ..replyEventNotifier.value = Event(
        content: {'body': 'Hello', 'msgtype': MessageTypes.Text},
        type: EventTypes.Message,
        eventId: r'$reply',
        senderId: '@bob:example.org',
        originServerTs: DateTime(2026, 11, 23),
        room: room,
      );

    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: L10n.localizationsDelegates,
        supportedLocales: L10n.supportedLocales,
        home: Scaffold(body: ReplyDisplay(controller)),
      ),
    );
    await tester.pump(const Duration(seconds: 1));

    expect(tester.takeException(), isNull);
    expect(find.byTooltip('Close'), findsOneWidget);
  });
}
