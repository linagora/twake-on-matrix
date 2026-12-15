import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/data/scheduled_message/datasources_impl/scheduled_message_source.provider.dart';
import 'package:twake_chat/domain/scheduled_message/exceptions/scheduled_message_exception.dart';
import 'package:twake_chat/pages/chat/scheduled_messages/providers/room_scheduled_messages_provider.dart';

import '../../../domain/scheduled_message/usecases/fake_scheduled_message_source.dart';

const _roomId = '!room:example.org';

void main() {
  late FakeScheduledMessageSource source;
  late ProviderContainer container;
  final scheduled = roomScheduledMessagesProvider(_roomId);

  setUp(() {
    source = FakeScheduledMessageSource();
    container = ProviderContainer.test(
      retry: (_, _) => null,
      overrides: [scheduledMessageSourceProvider.overrideWithValue(source)],
    );
  });

  Future<void> settle() async {
    for (var i = 0; i < 10; i++) {
      await Future<void>.delayed(Duration.zero);
    }
  }

  Future<Completer<void>> gatedRead(void Function() start) async {
    final gate = Completer<void>();
    source.listGate = gate;
    start();
    await settle();
    return gate;
  }

  Future<Completer<void>> firstRead() =>
      gatedRead(() => container.listen(scheduled, (_, _) {}));

  Future<Completer<void>> invalidatedRead() => gatedRead(() {
    container.invalidate(scheduled);
    container.read(scheduled);
  });

  void messagesArrive(int count) {
    for (var i = 0; i < count; i++) {
      container.read(scheduled.notifier).readAgain();
    }
  }

  test('messages after an invalidated read wait for the new read, then read '
      'once more', () async {
    final first = await firstRead();
    final second = await invalidatedRead();
    expect(source.calls, hasLength(2));
    first.complete();
    await settle();

    messagesArrive(3);
    await settle();
    expect(source.calls, hasLength(2));
    source.listGate = null;
    second.complete();
    await settle();

    expect(source.calls, hasLength(3));
  });

  test('a message during an invalidated read does not restart the new '
      'read', () async {
    final first = await firstRead();
    messagesArrive(1);
    final second = await invalidatedRead();
    expect(source.calls, hasLength(2));

    first.complete();
    await settle();
    expect(source.calls, hasLength(2));
    second.complete();
    await settle();

    expect(source.calls, hasLength(2));
    expect(container.read(scheduled).hasValue, isTrue);
  });

  test('a message during a failed read still reads once more', () async {
    source.listError = const ScheduledMessageRequestFailed();
    final first = await firstRead();
    messagesArrive(1);

    source.listGate = null;
    first.complete();
    await settle();

    expect(source.calls, hasLength(2));
    expect(container.read(scheduled).hasError, isTrue);
  });

  test('a message pending when the list is no longer watched starts no '
      'further read once the read in flight ends', () async {
    final gate = Completer<void>();
    source.listGate = gate;
    final subscription = container.listen(scheduled, (_, _) {});
    await settle();
    messagesArrive(1);

    subscription.close();
    await settle();
    expect(container.exists(scheduled), isFalse);
    source.listGate = null;
    gate.complete();
    await settle();

    expect(source.calls, hasLength(1));
  });
}
