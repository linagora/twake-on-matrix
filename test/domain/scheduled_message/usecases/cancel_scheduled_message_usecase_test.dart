import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/domain/scheduled_message/exceptions/scheduled_message_exception.dart';
import 'package:twake_chat/domain/scheduled_message/usecases/cancel_scheduled_message_usecase.dart';

import 'fake_scheduled_message_source.dart';

void main() {
  late FakeScheduledMessageSource source;
  late CancelScheduledMessageUseCase useCase;

  setUp(() {
    source = FakeScheduledMessageSource();
    useCase = CancelScheduledMessageUseCase(source: source);
  });

  test('cancels the scheduled message', () async {
    await useCase.execute('delay');
    expect(source.calls, ['cancel delay']);
  });

  test('passes on the typed error of the source', () async {
    source.cancelErrors['delay'] = const ScheduledMessageNotFound();
    await expectLater(
      useCase.execute('delay'),
      throwsA(isA<ScheduledMessageNotFound>()),
    );
  });
}
