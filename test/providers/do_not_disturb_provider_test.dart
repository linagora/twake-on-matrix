import 'package:flutter_test/flutter_test.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/presence/repositories/own_status_repository_impl.provider.dart';
import 'package:twake_chat/providers/active_user_id_provider.dart';
import 'package:twake_chat/providers/do_not_disturb_provider.dart';

import '../domain/presence/fake_own_status_repository.dart';

void main() {
  late String? active;

  ProviderContainer accounts() => ProviderContainer.test(
    retry: (_, _) => null,
    overrides: [
      activeUserIdProvider.overrideWith((ref) => active),
      for (final (userId, isOn) in [('@on:s', true), ('@off:s', false)])
        ownStatusRepositoryProvider(
          userId,
        ).overrideWithValue(FakeOwnStatusRepository(isDoNotDisturbOn: isOn)),
    ],
  );

  for (final (userId, isOn) in [(null, false), ('@on:s', true)]) {
    test('gives the rule of the active account ${userId ?? 'none'}', () async {
      active = userId;
      final rule = accounts().listen(activeDoNotDisturbProvider, (_, _) {});
      await pumpEventQueue();

      expect(rule.read(), AsyncData(isOn));
    });
  }

  test('follows the rule of the account that becomes active', () async {
    active = '@on:s';
    final container = accounts();
    final rule = container.listen(activeDoNotDisturbProvider, (_, _) {});
    await pumpEventQueue();
    active = '@off:s';
    container.invalidate(activeUserIdProvider);
    await pumpEventQueue();

    expect(rule.read(), const AsyncData(false));
  });
}
