import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:mockito/annotations.dart';
import 'package:mockito/mockito.dart';
import 'package:twake_chat/domain/thread/entities/movable_message.dart';
import 'package:twake_chat/domain/thread/policy/move_to_thread_policy.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/thread/movable_message_extension.dart';

import 'movable_message_extension_test.mocks.dart';

@GenerateNiceMocks([MockSpec<Client>(), MockSpec<Room>(), MockSpec<Timeline>()])
void main() {
  const me = '@me:example.com';
  const quotedId = r'$quoted';
  const policy = MoveToThreadPolicy(threadsEnabled: true);
  const reply = {
    'msgtype': 'm.text',
    'body': 'hello',
    'm.relates_to': {
      'm.in_reply_to': {'event_id': quotedId},
    },
  };

  late MockRoom room;
  late MockTimeline timeline;

  setUp(() {
    final client = MockClient();
    room = MockRoom();
    timeline = MockTimeline();
    when(client.userID).thenReturn(me);
    when(room.client).thenReturn(client);
    when(room.id).thenReturn('!room:example.com');
    when(room.canSendDefaultMessages).thenReturn(true);
    when(timeline.events).thenReturn([]);
  });

  Event eventOf({
    Map<String, Object?> content = reply,
    String senderId = me,
    EventStatus status = EventStatus.synced,
    Map<String, Object?>? unsigned,
    String eventId = r'$reply',
  }) => Event(
    content: content,
    type: EventTypes.Message,
    eventId: eventId,
    senderId: senderId,
    status: status,
    originServerTs: DateTime(2026),
    unsigned: unsigned,
    room: room,
  );

  MovableMessage movableOf(Event event, {bool inThreadScreen = false}) =>
      event.toMovableMessage(
        timeline: timeline,
        startsThread: false,
        inThreadScreen: inThreadScreen,
      );

  test('toMovableMessage_ownSentReplyInTheRoom_isMovable', () {
    final movable = movableOf(eventOf());

    expect(movable.quotedEventId, quotedId);
    expect(policy.allows(movable), isTrue);
  });

  test('toMovableMessage_inADirectChatThePeerLeft_isNotMovable', () {
    when(room.isAbandonedDMRoom).thenReturn(true);

    final movable = movableOf(eventOf());

    expect(movable.traits, isNot(contains(MovableMessageTrait.postable)));
    expect(policy.allows(movable), isFalse);
  });

  test('toMovableMessage_messageOfSomeoneElse_isNotMovable', () {
    final movable = movableOf(eventOf(senderId: '@bob:example.com'));

    expect(movable.traits, isNot(contains(MovableMessageTrait.own)));
    expect(policy.allows(movable), isFalse);
  });

  test('toMovableMessage_messageNotSentYet_isNotMovable', () {
    final movable = movableOf(eventOf(status: EventStatus.sending));

    expect(movable.traits, isNot(contains(MovableMessageTrait.sent)));
    expect(policy.allows(movable), isFalse);
  });

  test('toMovableMessage_replyOfAThread_isNotMovable', () {
    final movable = movableOf(
      eventOf(
        content: {
          'msgtype': 'm.text',
          'body': 'hello',
          'm.relates_to': {'rel_type': 'm.thread', 'event_id': r'$root'},
        },
      ),
    );

    expect(movable.traits, contains(MovableMessageTrait.inThread));
    expect(policy.allows(movable), isFalse);
  });

  test('toMovableMessage_onTheThreadScreen_isNotMovable', () {
    final movable = movableOf(eventOf(), inThreadScreen: true);

    expect(policy.allows(movable), isFalse);
  });

  test('toMovableMessage_notice_isNotMovable', () {
    final movable = movableOf(
      eventOf(content: {...reply, 'msgtype': 'm.notice'}),
    );

    expect(movable.traits, isNot(contains(MovableMessageTrait.copyableType)));
    expect(policy.allows(movable), isFalse);
  });

  test('toMovableMessage_messageThatQuotesNothing_isNotMovable', () {
    final movable = movableOf(
      eventOf(content: {'msgtype': 'm.text', 'body': 'hello'}),
    );

    expect(movable.quotedEventId, isNull);
    expect(policy.allows(movable), isFalse);
  });

  test('toMovableMessage_replyToADeletedMessage_isNotMovable', () {
    when(timeline.events).thenReturn([
      eventOf(
        eventId: quotedId,
        content: const {},
        unsigned: {
          'redacted_because': {
            'type': EventTypes.Redaction,
            'event_id': r'$redaction',
            'sender': me,
            'origin_server_ts': 0,
            'content': <String, Object?>{},
          },
        },
      ),
    ]);

    final movable = movableOf(eventOf());

    expect(movable.traits, contains(MovableMessageTrait.quotesDeletedMessage));
    expect(policy.allows(movable), isFalse);
  });
}
