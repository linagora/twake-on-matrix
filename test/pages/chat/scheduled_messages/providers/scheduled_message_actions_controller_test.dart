import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/data/scheduled_message/datasources_impl/scheduled_message_source.provider.dart';
import 'package:twake_chat/domain/account/exceptions/account_exception.dart';
import 'package:twake_chat/domain/scheduled_message/entities/scheduled_message.dart';
import 'package:twake_chat/domain/scheduled_message/exceptions/scheduled_message_exception.dart';
import 'package:twake_chat/pages/chat/scheduled_messages/providers/room_scheduled_messages_provider.dart';
import 'package:twake_chat/pages/chat/scheduled_messages/providers/scheduled_message_actions_controller.dart';
import 'package:twake_chat/pages/chat/scheduled_messages/states/scheduled_message_actions_state.dart';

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
    expect(
      await actions.sendNow(message),
      ScheduledMessageActionResult.ignoredWhileBusy,
    );
    expect(container.read(busy).isBusy, isTrue);
    source.actionGate!.complete();
    expect(await first, ScheduledMessageActionResult.done);

    expect(source.calls, ['cancel a', 'list $_roomId']);
    expect(container.read(busy).isBusy, isFalse);
  });

  test('a failed read of the list after a done action keeps the action '
      'done', () async {
    final source = FakeScheduledMessageSource()
      ..messages = [message]
      ..listError = const ScheduledMessagesUnsupported();
    final container = ProviderContainer.test(
      retry: (_, _) => null,
      overrides: [scheduledMessageSourceProvider.overrideWithValue(source)],
    );
    final busy = scheduledMessageActionsControllerProvider(_roomId);
    container.listen(busy, (_, _) {});

    await container.read(busy.notifier).cancel(message);

    expect(source.calls, ['cancel a', 'list $_roomId']);
    expect(source.messages, isEmpty);
    expect(container.read(busy).isBusy, isFalse);
  });

  test('an action that ends once no account is active is done and no longer '
      'busy', () async {
    var hasActiveAccount = true;
    final source = FakeScheduledMessageSource()
      ..messages = [message]
      ..actionGate = Completer<void>();
    final container = ProviderContainer.test(
      retry: (_, _) => null,
      overrides: [
        scheduledMessageSourceProvider.overrideWith(
          (_) =>
              hasActiveAccount ? source : throw const NoActiveClientException(),
        ),
      ],
    );
    final busy = scheduledMessageActionsControllerProvider(_roomId);
    container.listen(busy, (_, _) {});

    final action = container.read(busy.notifier).cancel(message);
    hasActiveAccount = false;
    container.invalidate(scheduledMessageSourceProvider);
    source.actionGate!.complete();

    await expectLater(action, completes);
    expect(source.calls, ['cancel a']);
    expect(container.read(busy).isBusy, isFalse);
  });

  test('a read of the list that fails with an Error still ends the busy '
      'state and lets the controller go', () async {
    final source = _ListFailsWithError()..messages = [message];
    final container = ProviderContainer.test(
      retry: (_, _) => null,
      overrides: [scheduledMessageSourceProvider.overrideWithValue(source)],
    );
    final busy = scheduledMessageActionsControllerProvider(_roomId);
    final listener = container.listen(busy, (_, _) {});

    await expectLater(
      container.read(busy.notifier).cancel(message),
      throwsStateError,
    );
    expect(container.read(busy).isBusy, isFalse);
    listener.close();
    await container.pump();

    expect(container.exists(busy), isFalse);
  });

  test('an action during a read of the list waits for that read, then reads '
      'once more', () async {
    final source = FakeScheduledMessageSource()
      ..messages = [message]
      ..listGate = Completer<void>();
    final container = ProviderContainer.test(
      retry: (_, _) => null,
      overrides: [scheduledMessageSourceProvider.overrideWithValue(source)],
    );
    final list = roomScheduledMessagesProvider(_roomId);
    container.listen(list, (_, _) {});
    final busy = scheduledMessageActionsControllerProvider(_roomId);
    container.listen(busy, (_, _) {});
    await container.pump();
    final readInFlight = source.listGate!;
    source.listGate = null;

    final action = container.read(busy.notifier).cancel(message);
    await container.pump();
    expect(source.calls, ['list $_roomId', 'cancel a']);
    expect(container.read(busy).isBusy, isTrue);
    readInFlight.complete();

    expect(await action, ScheduledMessageActionResult.done);
    expect(source.calls, ['list $_roomId', 'cancel a', 'list $_roomId']);
    expect(container.read(list).value, isEmpty);
    expect(container.read(busy).isBusy, isFalse);
  });

  test('an action that ends after the container is gone throws '
      'nothing', () async {
    final source = FakeScheduledMessageSource()
      ..messages = [message]
      ..actionGate = Completer<void>();
    final container = ProviderContainer.test(
      retry: (_, _) => null,
      overrides: [scheduledMessageSourceProvider.overrideWithValue(source)],
    );
    final busy = scheduledMessageActionsControllerProvider(_roomId);
    container.listen(busy, (_, _) {});

    final action = container.read(busy.notifier).cancel(message);
    container.dispose();
    source.actionGate!.complete();

    await expectLater(action, completes);
    expect(source.calls, ['cancel a']);
  });
}

class _ListFailsWithError extends FakeScheduledMessageSource {
  @override
  Future<List<ScheduledMessage>> list(String roomId) async =>
      throw StateError('list');
}
