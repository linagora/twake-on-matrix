import 'package:flutter_test/flutter_test.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/presence/repositories/own_status_repository_impl.provider.dart';
import 'package:twake_chat/domain/account/entities/accounts_state.dart';
import 'package:twake_chat/providers/accounts_provider.dart';
import 'package:twake_chat/providers/active_user_id_provider.dart';
import 'package:twake_chat/providers/do_not_disturb_provider.dart';

import '../domain/presence/fake_own_status_repository.dart';

void main() {
  late String? active;
  late AccountsState accountsState;

  ProviderContainer accounts() => ProviderContainer.test(
    retry: (_, _) => null,
    overrides: [
      activeUserIdProvider.overrideWith((ref) => active),
      accountsProvider.overrideWithBuild((_, _) => accountsState),
      for (final (userId, isOn) in [('@on:s', true), ('@off:s', false)])
        ownStatusRepositoryProvider(
          userId,
        ).overrideWithValue(FakeOwnStatusRepository(isDoNotDisturbOn: isOn)),
    ],
  );

  for (final (name, state, isOn) in [
    ('none', const AccountsState.noAccount(), false),
    (
      'being switched',
      const AccountsState.switching(accounts: [], from: 'a', to: 'b', seq: 1),
      true,
    ),
  ]) {
    test('without an active account ($name) gives $isOn', () async {
      active = null;
      accountsState = state;
      final rule = accounts().listen(activeDoNotDisturbProvider, (_, _) {});
      await pumpEventQueue();

      expect(rule.read(), AsyncData(isOn));
    });
  }

  for (final (userId, isOn) in [('@on:s', true), ('@off:s', false)]) {
    test('gives the rule of the active account $userId', () async {
      active = userId;
      final rule = accounts().listen(activeDoNotDisturbProvider, (_, _) {});
      await pumpEventQueue();

      expect(rule.read(), AsyncData(isOn));
    });
  }

  test('is on while the account is switched, then follows its rule', () async {
    active = null;
    accountsState = const AccountsState.noAccount();
    final container = accounts();
    final rule = container.listen(activeDoNotDisturbProvider, (_, _) {});
    await pumpEventQueue();
    accountsState = const AccountsState.switching(
      accounts: [],
      from: 'a',
      to: 'b',
      seq: 1,
    );
    container.invalidate(accountsProvider);
    await pumpEventQueue();
    expect(rule.read(), const AsyncData(true));

    active = '@off:s';
    container.invalidate(activeUserIdProvider);
    await pumpEventQueue();

    expect(rule.read(), const AsyncData(false));
  });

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
