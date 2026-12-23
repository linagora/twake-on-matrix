import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
import 'package:matrix/matrix.dart';
// ignore: implementation_imports
import 'package:matrix/src/models/timeline_chunk.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/chat/events/message_time.dart';

import '../../../fake_client.dart';

Future<void> main() async {
  TestWidgetsFlutterBinding.ensureInitialized();

  final client = await getClient();
  final room = Room(id: '!room:example.abc', client: client);

  Event original() => Event(
    content: {'body': 'Edit me', 'msgtype': MessageTypes.Text},
    type: EventTypes.Message,
    eventId: '\$original',
    senderId: '@alice:example.abc',
    originServerTs: DateTime.fromMillisecondsSinceEpoch(1700000000000),
    room: room,
  );

  Event edit() => Event(
    content: {
      'body': '* Edited',
      'msgtype': MessageTypes.Text,
      'm.new_content': {'body': 'Edited', 'msgtype': MessageTypes.Text},
      'm.relates_to': {
        'rel_type': RelationshipTypes.edit,
        'event_id': '\$original',
      },
    },
    type: EventTypes.Message,
    eventId: '\$edit',
    senderId: '@alice:example.abc',
    originServerTs: DateTime.fromMillisecondsSinceEpoch(1700000060000),
    room: room,
  );

  Event redaction() => Event(
    content: {},
    type: EventTypes.Redaction,
    eventId: '\$redaction',
    senderId: '@alice:example.abc',
    redacts: '\$original',
    originServerTs: DateTime.fromMillisecondsSinceEpoch(1700000120000),
    room: room,
  );

  Timeline timelineWithEdit() {
    final timeline = Timeline(
      room: room,
      chunk: TimelineChunk(events: []),
    );
    timeline.addAggregatedEvent(edit());
    return timeline;
  }

  Event failedEdit({
    String senderId = '@alice:example.abc',
    String eventId = 'txid-failed',
    int ts = 1700000090000,
  }) => Event(
    content: edit().content,
    type: EventTypes.Message,
    eventId: eventId,
    senderId: senderId,
    originServerTs: DateTime.fromMillisecondsSinceEpoch(ts),
    status: EventStatus.error,
    room: room,
  );

  Timeline timelineOf(List<Event> edits) {
    final timeline = Timeline(
      room: room,
      chunk: TimelineChunk(events: []),
    );
    for (final event in edits) {
      timeline.addAggregatedEvent(event);
    }
    return timeline;
  }

  Future<void> pumpMessageTime(
    WidgetTester tester, {
    required Event event,
    required Timeline timeline,
    Future<void> Function(Event)? onRetry,
  }) {
    return tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: L10n.localizationsDelegates,
        supportedLocales: L10n.supportedLocales,
        home: Scaffold(
          body: MessageTime(
            event: event,
            showSeenIcon: false,
            timeline: timeline,
            timelineOverlayMessage: false,
            room: room,
            onRetryTextMessage: onRetry,
          ),
        ),
      ),
    );
  }

  testWidgets('GIVEN a pinned message\n'
      'THEN the pin is read as a label, not as a button\n', (tester) async {
    final handle = tester.ensureSemantics();
    final pinnedRoom = Room(id: '!pinned:example.abc', client: client)
      ..setState(
        StrippedStateEvent(
          type: EventTypes.RoomPinnedEvents,
          content: {
            'pinned': ['\$original'],
          },
          senderId: '@alice:example.abc',
          stateKey: '',
        ),
      );
    final event = Event.fromJson(original().toJson(), pinnedRoom);

    await pumpMessageTime(
      tester,
      event: event,
      timeline: Timeline(
        room: pinnedRoom,
        chunk: TimelineChunk(events: []),
      ),
    );

    final pin = tester.getSemantics(find.byIcon(Icons.push_pin_outlined));
    expect(pin.label, contains('Pin'));
    expect(pin, isNot(containsSemantics(isButton: true)));
    expect(pin, isNot(containsSemantics(hasEnabledState: true)));
    handle.dispose();
  });

  testWidgets('GIVEN an edited message\n'
      'THEN the edited tag is shown\n', (tester) async {
    await pumpMessageTime(
      tester,
      event: original(),
      timeline: timelineWithEdit(),
    );

    expect(find.text('edited '), findsOneWidget);
  });

  testWidgets('GIVEN an edited message\n'
      'THEN the original send time is shown\n', (tester) async {
    final event = original();
    final editTime = DateFormat('HH:mm').format(edit().originServerTs);
    final sendTime = DateFormat('HH:mm').format(event.originServerTs);

    await pumpMessageTime(tester, event: event, timeline: timelineWithEdit());

    expect(sendTime, isNot(editTime));
    expect(find.text(sendTime), findsOneWidget);
    expect(find.text(editTime), findsNothing);
  });

  testWidgets('GIVEN an edited message that was deleted\n'
      'THEN the edited tag is hidden\n', (tester) async {
    final event = original()..setRedactionEvent(redaction());

    await pumpMessageTime(tester, event: event, timeline: timelineWithEdit());

    expect(event.redacted, isTrue);
    expect(find.text('edited '), findsNothing);
  });

  testWidgets('GIVEN a sent message whose last edit failed\n'
      'THEN a retry of that edit is offered\n', (tester) async {
    final retried = <Event>[];

    await pumpMessageTime(
      tester,
      event: original(),
      timeline: timelineOf([edit(), failedEdit()]),
      onRetry: (event) async => retried.add(event),
    );
    await tester.tap(find.text('Tap to retry'));

    expect(retried.single.eventId, 'txid-failed');
  });

  testWidgets('GIVEN a failed edit followed by a sent one\n'
      'THEN no retry is offered\n', (tester) async {
    await pumpMessageTime(
      tester,
      event: original(),
      timeline: timelineOf([failedEdit(ts: 1700000030000), edit()]),
    );

    expect(find.text('Tap to retry'), findsNothing);
  });

  testWidgets('GIVEN a failed edit followed by an event that is no message\n'
      'THEN a retry of that edit is still offered\n', (tester) async {
    final unreadable = Event(
      content: edit().content,
      type: EventTypes.Encrypted,
      eventId: '\$unreadable',
      senderId: '@alice:example.abc',
      originServerTs: DateTime.fromMillisecondsSinceEpoch(1700000100000),
      room: room,
    );

    await pumpMessageTime(
      tester,
      event: original(),
      timeline: timelineOf([failedEdit(), unreadable]),
    );

    expect(find.text('Tap to retry'), findsOneWidget);
  });

  testWidgets('GIVEN a failed edit signed by someone else\n'
      'THEN no retry is offered\n', (tester) async {
    await pumpMessageTime(
      tester,
      event: original(),
      timeline: timelineOf([failedEdit(senderId: '@mallory:example.abc')]),
    );

    expect(find.text('Tap to retry'), findsNothing);
  });

  testWidgets('GIVEN a deleted message with a failed edit\n'
      'THEN no retry is offered\n', (tester) async {
    final event = original()..setRedactionEvent(redaction());

    await pumpMessageTime(
      tester,
      event: event,
      timeline: timelineOf([failedEdit()]),
    );

    expect(find.text('Tap to retry'), findsNothing);
  });
}
