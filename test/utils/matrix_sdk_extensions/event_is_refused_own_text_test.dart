import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/event_extension.dart';

import '../../fake_client.dart';

Future<void> main() async {
  final client = await getClient();
  final room = Room(id: '!room:example.abc', client: client);

  Event event({
    required EventStatus status,
    String msgtype = MessageTypes.Text,
    String type = EventTypes.Message,
    String? senderId,
  }) => Event(
    content: {'body': 'Hello', 'msgtype': msgtype},
    type: type,
    eventId: 'txn',
    senderId: senderId ?? client.userID!,
    originServerTs: DateTime.now(),
    room: room,
    status: status,
  );

  test('a failed own text was refused', () {
    expect(event(status: EventStatus.error).isRefusedOwnText, isTrue);
  });

  test('a pending own text was not refused', () {
    expect(event(status: EventStatus.sending).isRefusedOwnText, isFalse);
  });

  test('a failed file is not a refused text: it has its own retry', () {
    expect(
      event(
        status: EventStatus.error,
        msgtype: MessageTypes.Image,
      ).isRefusedOwnText,
      isFalse,
    );
  });

  test('a failed poll is not a refused text', () {
    expect(
      event(
        status: EventStatus.error,
        type: PollEventContent.startType,
      ).isRefusedOwnText,
      isFalse,
    );
  });

  test('a failed text of someone else is not ours', () {
    expect(
      event(
        status: EventStatus.error,
        senderId: '@other:example.abc',
      ).isRefusedOwnText,
      isFalse,
    );
  });
}
