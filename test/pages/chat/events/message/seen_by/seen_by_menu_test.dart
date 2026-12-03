import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:matrix/src/models/timeline_chunk.dart';
import 'package:twake_chat/pages/chat/events/message/message_content_with_timestamp_builder.dart';
import 'package:twake_chat/pages/chat/events/message/message_context_menu_action.dart';

import '../../../../../lenient_database.dart';

void main() {
  late Room groupRoom;
  late Room directRoom;

  setUpAll(() async {
    groupRoom = await getLenientRoom('!group:example.com');
    directRoom = await getLenientDirectRoom();
  });

  Event message({
    required Room room,
    String? senderId,
    EventStatus status = EventStatus.sent,
  }) => Event(
    content: {'body': 'Hello', 'msgtype': MessageTypes.Text},
    type: EventTypes.Message,
    eventId: r'$message',
    senderId: senderId ?? room.client.userID!,
    status: status,
    originServerTs: DateTime.utc(2026, 12, 1, 10),
    room: room,
  );

  Timeline timelineOf({required bool allowNewEvent}) => Timeline(
    room: groupRoom,
    chunk: TimelineChunk(events: [message(room: groupRoom)]),
  )..allowNewEvent = allowNewEvent;

  test('a live timeline gives its loaded event ids', () {
    final timeline = timelineOf(allowNewEvent: true);

    expect(
      MessageContentWithTimestampBuilder.newestLoadedEventIdsOf(timeline),
      [r'$message'],
    );
    timeline.cancelSubscriptions();
  });

  test('a timeline after a jump to an older message gives no ids', () {
    final timeline = timelineOf(allowNewEvent: false);

    expect(
      MessageContentWithTimestampBuilder.newestLoadedEventIdsOf(timeline),
      isEmpty,
    );
    timeline.cancelSubscriptions();
  });

  test('offers Seen by on a sent message in a group room', () {
    expect(
      MessageContentWithTimestampBuilder.offersSeenBy(message(room: groupRoom)),
      isTrue,
    );
  });

  test("offers Seen by on someone else's message", () {
    expect(
      MessageContentWithTimestampBuilder.offersSeenBy(
        message(room: groupRoom, senderId: '@bob:example.com'),
      ),
      isTrue,
    );
  });

  test('does not offer Seen by in a direct room', () {
    expect(directRoom.isDirectChat, isTrue);
    expect(
      MessageContentWithTimestampBuilder.offersSeenBy(
        message(room: directRoom),
      ),
      isFalse,
    );
  });

  test('does not offer Seen by on a message still sending', () {
    expect(
      MessageContentWithTimestampBuilder.offersSeenBy(
        message(room: groupRoom, status: EventStatus.sending),
      ),
      isFalse,
    );
  });

  testWidgets('Seen by pops seenBy', (tester) async {
    Object? result;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              result = await Navigator.of(context).push<Object?>(
                MaterialPageRoute<Object?>(
                  builder: (menuContext) => TextButton(
                    onPressed: () =>
                        MessageContextMenuAction.seenBy.onTap(menuContext),
                    child: const Text('menu'),
                  ),
                ),
              );
            },
            child: const Text('open'),
          ),
        ),
      ),
    );

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('menu'));
    await tester.pumpAndSettle();

    expect(result, 'seenBy');
  });
}
