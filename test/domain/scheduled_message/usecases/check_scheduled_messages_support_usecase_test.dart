import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/domain/scheduled_message/usecases/check_scheduled_messages_support_usecase.dart';

import 'fake_scheduled_message_source.dart';

void main() {
  late FakeScheduledMessageSource source;
  late CheckScheduledMessagesSupportUseCase useCase;

  setUp(() {
    source = FakeScheduledMessageSource();
    useCase = CheckScheduledMessagesSupportUseCase(source: source);
  });

  test('is true when the source supports scheduled messages', () async {
    expect(await useCase.execute(), isTrue);
  });

  test('is false when the source does not', () async {
    source.supported = false;
    expect(await useCase.execute(), isFalse);
  });
}
