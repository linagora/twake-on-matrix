import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/task_event_extension.dart';

import '../../fake_client.dart';

void main() {
  late Room room;

  setUpAll(() async {
    room = Room(client: await getClient(), id: '!test:example.com');
  });

  Event event({
    String type = EventTypes.Message,
    String messageType = MessageTypes.Text,
    EventStatus status = EventStatus.synced,
  }) => Event(
    senderId: '@user:example.com',
    type: type,
    room: room,
    eventId: r'$event',
    content: {'msgtype': messageType, 'body': 'hello'},
    originServerTs: DateTime.utc(2026, 12, 21),
    status: status,
  );

  test('a sent message can become a task, with or without text', () {
    expect(event().canBecomeTask, isTrue);
    expect(event(messageType: MessageTypes.Image).canBecomeTask, isTrue);
  });

  test('a message that is sending, unreadable or a notice cannot', () {
    expect(event(status: EventStatus.sending).canBecomeTask, isFalse);
    expect(event(type: EventTypes.Encrypted).canBecomeTask, isFalse);
    expect(
      event(messageType: MessageTypes.BadEncrypted).canBecomeTask,
      isFalse,
    );
    expect(event(messageType: MessageTypes.Notice).canBecomeTask, isFalse);
  });
}
