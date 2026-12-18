import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/data/scheduled_message/datasources_impl/scheduled_message_source.provider.dart';
import 'package:twake_chat/domain/scheduled_message/exceptions/scheduled_message_exception.dart';
import 'package:twake_chat/pages/chat/schedule/providers/schedule_message_controller.dart';
import 'package:twake_chat/pages/chat/schedule/states/schedule_message_state.dart';

import '../../../domain/scheduled_message/usecases/fake_scheduled_message_source.dart';

void main() {
  late FakeScheduledMessageSource source;
  late ProviderContainer container;
  final scheduling = scheduleMessageControllerProvider(
    accountId: 'account',
    roomId: '!room:example.org',
  );
  final sendAt = DateTime(2030);

  setUp(() {
    source = FakeScheduledMessageSource();
    container = ProviderContainer.test(
      overrides: [scheduledMessageSourceProvider.overrideWithValue(source)],
      retry: (_, _) => null,
    );
  });

  List<ScheduleMessageState> listen() {
    final states = <ScheduleMessageState>[];
    container.listen(scheduling, (_, next) => states.add(next));
    return states;
  }

  test('a scheduled message goes back to idle, so a later listener does not '
      'see it', () async {
    final states = listen();

    final scheduled = await container
        .read(scheduling.notifier)
        .schedule(text: 'hello', sendAt: sendAt);

    expect(scheduled, isTrue);
    expect(states, [
      const ScheduleMessageState.sending(text: 'hello'),
      const ScheduleMessageState.scheduled(text: 'hello'),
      const ScheduleMessageState.idle(),
    ]);
    expect(container.read(scheduling), const ScheduleMessageState.idle());
  });

  test('a second message while one is being scheduled is refused', () async {
    source.scheduleGate = Completer<void>();
    listen();
    final first = container
        .read(scheduling.notifier)
        .schedule(text: 'hello', sendAt: sendAt);

    await expectLater(
      container
          .read(scheduling.notifier)
          .schedule(text: 'again', sendAt: sendAt),
      throwsStateError,
    );

    source.scheduleGate!.complete();
    expect(await first, isTrue);
    expect(source.calls, ['schedule hello null']);
  });

  test('a refusal with nobody listening is kept until it is read', () async {
    source.scheduleError = const ScheduledMessageLimitReached();

    final scheduled = await container
        .read(scheduling.notifier)
        .schedule(text: 'hello', sendAt: sendAt);
    await container.pump();

    expect(scheduled, isFalse);
    expect(
      container.read(scheduling),
      const ScheduleMessageState.failed(
        text: 'hello',
        error: ScheduledMessageLimitReached(),
      ),
    );
    container.read(scheduling.notifier).acknowledgeFailure();
    expect(container.read(scheduling), const ScheduleMessageState.idle());
  });

  test(
    'an answer that arrives after the container is gone does nothing',
    () async {
      source.scheduleGate = Completer<void>();
      final answer = container
          .read(scheduling.notifier)
          .schedule(text: 'hello', sendAt: sendAt);

      container.dispose();
      source.scheduleGate!.complete();

      expect(await answer, isTrue);
    },
  );
}
