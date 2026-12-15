import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/data/scheduled_message/datasources_impl/scheduled_message_source.provider.dart';
import 'package:twake_chat/domain/scheduled_message/entities/scheduled_message.dart';
import 'package:twake_chat/pages/chat/scheduled_messages/providers/scheduled_message_actions_controller.dart';

import '../../../../domain/scheduled_message/usecases/fake_scheduled_message_source.dart';

const _roomId = '!room:example.org';

void main() {
  final message = ScheduledMessage(
    id: 'a',
    roomId: _roomId,
    text: 'later',
    sendAt: DateTime(2026, 6, 16, 10),
    content: const {},
  );

  test('a second action while one runs is ignored', () async {
    final source = FakeScheduledMessageSource()
      ..messages = [message]
      ..actionGate = Completer<void>();
    final container = ProviderContainer.test(
      retry: (_, _) => null,
      overrides: [scheduledMessageSourceProvider.overrideWithValue(source)],
    );
    final busy = scheduledMessageActionsControllerProvider(_roomId);
    container.listen(busy, (_, _) {});
    final actions = container.read(busy.notifier);

    final first = actions.cancel(message);
    await actions.sendNow(message);
    expect(container.read(busy), isTrue);
    source.actionGate!.complete();
    await first;

    expect(source.calls, ['cancel a', 'list $_roomId']);
    expect(container.read(busy), isFalse);
  });
}
