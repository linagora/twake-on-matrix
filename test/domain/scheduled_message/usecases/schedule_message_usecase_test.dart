import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/domain/scheduled_message/exceptions/scheduled_message_exception.dart';
import 'package:twake_chat/domain/scheduled_message/policy/scheduled_text_policy.dart';
import 'package:twake_chat/domain/scheduled_message/usecases/schedule_message_usecase.dart';
import 'package:twake_chat/domain/services/message_splitter.dart';

import 'fake_scheduled_message_source.dart';

void main() {
  late FakeScheduledMessageSource source;
  late ScheduleMessageUseCase useCase;

  setUp(() {
    source = FakeScheduledMessageSource();
    useCase = ScheduleMessageUseCase(
      source: source,
      policy: const ScheduledTextPolicy(MessageSplitter(maxLength: 5)),
    );
  });

  Future<void> execute(String text) => useCase.execute(
    roomId: '!room:hs.test',
    text: text,
    sendAt: DateTime.utc(2027),
    replyToEventId: r'$replied',
  );

  test('schedules a text that fits in one message', () async {
    await execute('hello');
    expect(source.calls, [r'schedule hello $replied']);
  });

  test('refuses a text that would be split', () async {
    await expectLater(
      execute('hello!'),
      throwsA(isA<ScheduledMessageTextTooLong>()),
    );
    expect(source.calls, isEmpty);
  });

  test('refuses a blank text', () async {
    await expectLater(
      execute(' \n '),
      throwsA(isA<ScheduledMessageTextEmpty>()),
    );
    expect(source.calls, isEmpty);
  });

  for (final text in ['/me ', '/me   ', '/ME \n']) {
    test('refuses the emote ${jsonEncode(text)} with a blank text', () async {
      await expectLater(
        execute(text),
        throwsA(isA<ScheduledMessageTextEmpty>()),
      );
      expect(source.calls, isEmpty);
    });
  }

  test('schedules an emote with a text', () async {
    await execute('/me a');
    expect(source.calls, [r'schedule /me a $replied']);
  });
}
