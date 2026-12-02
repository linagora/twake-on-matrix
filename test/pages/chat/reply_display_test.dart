// ignore_for_file: implementation_imports

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:matrix/src/models/timeline_chunk.dart';
import 'package:twake_chat/config/themes.dart';
import 'package:twake_chat/di/global/get_it_initializer.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/chat/chat.dart';
import 'package:twake_chat/pages/chat/events/reply_content.dart';
import 'package:twake_chat/pages/chat/reply_display.dart';
import 'package:twake_chat/pages/chat/reply_display_style.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';

import '../../fake_client.dart';

class _FakeChatController implements ChatController {
  _FakeChatController(this.timeline);

  @override
  Timeline? timeline;

  @override
  final replyEventNotifier = ValueNotifier<Event?>(null);

  @override
  String toString({DiagnosticLevel minLevel = DiagnosticLevel.info}) =>
      '_FakeChatController';

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

void main() {
  late Room room;
  late Event original;
  late _FakeChatController controller;

  setUp(() {
    room = Room(
      id: '!room:example.org',
      client: Client('reply-display-test', database: MockDatabase()),
    );
    room.setState(
      User(
        '@bob:example.org',
        displayName: 'Bob',
        membership: 'join',
        room: room,
      ),
    );
    original = Event(
      content: {'msgtype': MessageTypes.Text, 'body': 'See you at noon'},
      type: EventTypes.Message,
      eventId: r'$original:example.org',
      senderId: '@bob:example.org',
      originServerTs: DateTime.fromMillisecondsSinceEpoch(1432735824653),
      status: EventStatus.synced,
      room: room,
    );
    controller = _FakeChatController(
      Timeline(
        room: room,
        chunk: TimelineChunk(events: [original]),
      ),
    );
    getIt.registerSingleton(ResponsiveUtils());
  });

  tearDown(() async {
    controller.replyEventNotifier.dispose();
    await getIt.reset();
  });

  Future<void> pumpReplyDisplay(WidgetTester tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(400, 900);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      Builder(
        builder: (context) => MaterialApp(
          localizationsDelegates: const [
            L10n.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
          ],
          supportedLocales: L10n.supportedLocales,
          theme: TwakeThemes.buildTheme(context, Brightness.light, null),
          home: Scaffold(
            body: Align(
              alignment: Alignment.bottomCenter,
              child: ValueListenableBuilder(
                valueListenable: controller.replyEventNotifier,
                builder: (context, _, _) => ReplyDisplay(controller),
              ),
            ),
          ),
        ),
      ),
    );
  }

  testWidgets('opens the preview of the reply without overflowing', (
    tester,
  ) async {
    await pumpReplyDisplay(tester);

    controller.replyEventNotifier.value = original;
    await tester.pump();
    for (var i = 0; i < 70; i++) {
      await tester.pump(const Duration(milliseconds: 4));
      expect(tester.takeException(), isNull);
    }
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.byType(ReplyContent), findsOneWidget);
    expect(find.text('See you at noon'), findsOneWidget);
    expect(
      tester.getSize(find.byType(AnimatedContainer)).height,
      ReplyDisplayStyle.replyContainerHeight,
    );
  });
}
