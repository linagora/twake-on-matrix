import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/domain/scheduled_message/entities/scheduled_message.dart';
import 'package:twake_chat/domain/scheduled_message/exceptions/scheduled_message_exception.dart';
import 'package:twake_chat/domain/scheduled_message/policy/scheduled_text_policy.dart';
import 'package:twake_chat/domain/scheduled_message/usecases/reschedule_message_usecase.dart';
import 'package:twake_chat/domain/services/message_splitter.dart';

import 'fake_scheduled_message_source.dart';

void main() {
  late FakeScheduledMessageSource source;
  late RescheduleMessageUseCase useCase;
  final message = ScheduledMessage(
    id: 'old',
    roomId: '!room:hs.test',
    text: 'hello',
    sendAt: DateTime.utc(2027),
    content: const {'msgtype': 'm.text', 'body': 'hello'},
  );

  setUp(() {
    source = FakeScheduledMessageSource();
    useCase = RescheduleMessageUseCase(
      source: source,
      policy: const ScheduledTextPolicy(MessageSplitter(maxLength: 5)),
    );
  });

  Future<void> execute({String? text}) =>
      useCase.execute(message, sendAt: DateTime.utc(2028), text: text);

  test('creates the new one before it cancels the old one', () async {
    await execute(text: 'bye');
    expect(source.calls, ['again old bye', 'cancel old']);
  });

  test('copies the message when the text does not change', () async {
    await execute(text: 'hello');
    expect(source.calls, ['again old null', 'cancel old']);
  });

  test('checks an edited text', () async {
    await expectLater(
      execute(text: 'too long'),
      throwsA(isA<ScheduledMessageTextTooLong>()),
    );
    expect(source.calls, isEmpty);
  });

  test('keeps the old one when the new one is refused', () async {
    source.scheduleError = const ScheduledMessageLimitReached();

    await expectLater(execute(), throwsA(isA<ScheduledMessageLimitReached>()));
    expect(source.calls, ['again old null']);
  });

  test('cancels the new one when the old one cannot be cancelled', () async {
    source.cancelErrors['old'] = const ScheduledMessageNotFound();

    await expectLater(execute(), throwsA(isA<ScheduledMessageNotFound>()));
    expect(source.calls, ['again old null', 'cancel old', 'cancel new']);
  });

  test('reports the first failure when both cancels fail', () async {
    source.cancelErrors['old'] = const ScheduledMessageNotFound();
    source.cancelErrors['new'] = const ScheduledMessageRequestFailed();

    await expectLater(execute(), throwsA(isA<ScheduledMessageNotFound>()));
  });
}
