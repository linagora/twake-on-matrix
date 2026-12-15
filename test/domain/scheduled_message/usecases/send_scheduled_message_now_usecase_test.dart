import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/domain/scheduled_message/entities/scheduled_message.dart';
import 'package:twake_chat/domain/scheduled_message/exceptions/scheduled_message_exception.dart';
import 'package:twake_chat/domain/scheduled_message/usecases/send_scheduled_message_now_usecase.dart';

import 'fake_scheduled_message_source.dart';

void main() {
  late FakeScheduledMessageSource source;
  late SendScheduledMessageNowUseCase useCase;
  final message = ScheduledMessage(
    id: 'delay',
    roomId: '!room:hs.test',
    text: 'hello',
    sendAt: DateTime.utc(2027),
    content: const {'msgtype': 'm.text', 'body': 'hello'},
  );

  setUp(() {
    source = FakeScheduledMessageSource();
    useCase = SendScheduledMessageNowUseCase(source: source);
  });

  test('sends the scheduled message now', () async {
    await useCase.execute(message);
    expect(source.calls, ['send now delay']);
  });

  test('passes on the typed error of the source', () async {
    source.sendNowError = const ScheduledMessageRoomEncrypted();
    await expectLater(
      useCase.execute(message),
      throwsA(isA<ScheduledMessageRoomEncrypted>()),
    );
  });
}
