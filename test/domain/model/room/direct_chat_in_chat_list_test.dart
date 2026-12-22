import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:mockito/mockito.dart';
import 'package:twake_chat/domain/matrix_events/call_event_types.dart';
import 'package:twake_chat/domain/model/room/room_extension.dart';

import 'room_extension_test.mocks.dart';

MockRoom _directChatEndingWith(String type, Map<String, Object?> content) {
  final room = MockRoom();
  when(room.isDirectChat).thenReturn(true);
  when(room.lastEvent).thenReturn(
    Event(
      type: type,
      content: content,
      eventId: r'$last',
      senderId: '@bob:example.com',
      originServerTs: DateTime.utc(2026, 12, 15),
      room: room,
    ),
  );
  return room;
}

void main() {
  test('a direct chat ending with a message is listed', () {
    final room = _directChatEndingWith(EventTypes.Message, {
      'msgtype': 'm.text',
      'body': 'hi',
    });

    expect(room.isShowInChatList(), isTrue);
  });

  test('a direct chat ending with a ring is still listed', () {
    final room = _directChatEndingWith(RtcNotificationContent.eventType, {
      'notification_type': 'ring',
    });

    expect(room.isShowInChatList(), isTrue);
  });

  test('a direct chat ending with a call started is still listed', () {
    final room = _directChatEndingWith(CallEventTypes.callNotify, {
      'notify_type': 'notify',
    });

    expect(room.isShowInChatList(), isTrue);
  });

  test('a direct chat without any message yet is not listed', () {
    final room = _directChatEndingWith(EventTypes.RoomMember, {
      'membership': 'join',
    });

    expect(room.isShowInChatList(), isFalse);
  });
}
