import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/domain/scheduled_message/entities/scheduled_message.dart';
import 'package:twake_chat/domain/scheduled_message/usecases/get_scheduled_messages_usecase.dart';

import 'fake_scheduled_message_source.dart';

void main() {
  test('returns the scheduled messages of the room', () async {
    final message = ScheduledMessage(
      id: 'delay',
      roomId: '!room:hs.test',
      text: 'hello',
      sendAt: DateTime.utc(2027),
      content: const {'msgtype': 'm.text', 'body': 'hello'},
    );
    final source = FakeScheduledMessageSource()..messages = [message];

    final messages = await GetScheduledMessagesUseCase(
      source: source,
    ).execute('!room:hs.test');

    expect(messages, [message]);
    expect(source.calls, ['list !room:hs.test']);
  });
}
