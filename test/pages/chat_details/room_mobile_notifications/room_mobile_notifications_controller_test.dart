import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/data/room_notifications/repositories/mobile_notifications_repository_impl.provider.dart';
import 'package:twake_chat/domain/room_notifications/exceptions/mobile_notifications_exception.dart';
import 'package:twake_chat/pages/chat_details/room_mobile_notifications/room_mobile_notifications_controller.dart';

import 'fake_mobile_notifications_repository.dart';

const _roomId = '!team:example.org';

final _provider = roomMobileNotificationsControllerProvider(_roomId);

ProviderContainer _containerFor(FakeMobileNotificationsRepository repository) {
  final container = ProviderContainer.test(
    retry: (_, _) => null,
    overrides: [
      mobileNotificationsRepositoryProvider.overrideWithValue(repository),
    ],
  );
  container.listen(_provider, (_, _) {});
  return container;
}

void main() {
  test('shows what the repository reads, then its changes', () async {
    final repository = FakeMobileNotificationsRepository(isEnabled: false);
    final container = _containerFor(repository);

    expect(await container.read(_provider.future), isFalse);
    await pumpEventQueue();
    repository.changes.add(true);
    await pumpEventQueue();

    expect(container.read(_provider).value, isTrue);
  });

  test('shows the saved value without waiting for the sync', () async {
    final repository = FakeMobileNotificationsRepository();
    final container = _containerFor(repository);
    await container.read(_provider.future);

    await container.read(_provider.notifier).setEnabled(isEnabled: false);

    expect(repository.saves, [(roomId: _roomId, isEnabled: false)]);
    expect(container.read(_provider).value, isFalse);
  });

  test('keeps the value when the save fails', () async {
    final repository = FakeMobileNotificationsRepository()
      ..failure = const MobileNotificationsSaveFailedException(cause: 'x');
    final container = _containerFor(repository);
    await container.read(_provider.future);

    await expectLater(
      container.read(_provider.notifier).setEnabled(isEnabled: false),
      throwsA(isA<MobileNotificationsSaveFailedException>()),
    );

    expect(container.read(_provider).value, isTrue);
  });

  test('drops a save that ends after the account changed', () async {
    final first = FakeMobileNotificationsRepository()..hold = Completer<void>();
    final second = FakeMobileNotificationsRepository();
    final container = _containerFor(first);
    await container.read(_provider.future);

    final save = container
        .read(_provider.notifier)
        .setEnabled(isEnabled: false);
    container.updateOverrides([
      mobileNotificationsRepositoryProvider.overrideWithValue(second),
    ]);
    await container.read(_provider.future);
    first.hold!.complete();
    await save;

    expect(container.read(_provider).value, isTrue);
    expect(second.saves, isEmpty);
  });
}
