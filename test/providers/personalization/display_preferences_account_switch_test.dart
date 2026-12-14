import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/data/local/personalization/display_preferences_repository.provider.dart';
import 'package:twake_chat/domain/personalization/chat_list_search_style.dart';
import 'package:twake_chat/providers/analytics/analytics_providers.dart';
import 'package:twake_chat/providers/personalization/display_preferences_controller.dart';

import '../analytics/support/measured_accounts.dart';
import 'fake_display_preferences_repository.dart';

/// A display setting changed before the measurement is ready, then the user
/// switches account: the event is of the account that was active.
void main() {
  late MeasuredAccount alice;
  late MeasuredAccount bob;
  late FakeDisplayPreferencesRepository repository;
  late ProviderContainer container;

  setUp(() {
    alice = MeasuredAccount('@alice:example.com');
    bob = MeasuredAccount('@bob:example.com');
    repository = FakeDisplayPreferencesRepository();
    container = containerOf(
      [alice, bob],
      overrides: [
        displayPreferencesRepositoryProvider.overrideWithValue(repository),
      ],
    );
  });

  DisplayPreferencesController controller() =>
      container.read(displayPreferencesControllerProvider.notifier);

  Future<void> chooseSearchAtTheTop() async {
    await container.read(displayPreferencesControllerProvider.future);
    controller().setSearchStyle(ChatListSearchStyle.collapsing);
  }

  test('a setting changed while the service of Alice loads is not tracked '
      'for Bob', () async {
    alice.loading = Completer();
    await chooseSearchAtTheTop();

    container.switchTo(bob);
    await container.read(analyticsServiceProvider.future);
    alice.loading!.complete();
    await pumpEventQueue();

    expect(await bob.sentNames(), isEmpty);
  });

  test('a setting changed while the preferences load is not tracked for Bob '
      'when the account is switched meanwhile', () async {
    repository.holdLoads();
    controller().setSearchStyle(ChatListSearchStyle.collapsing);
    await pumpEventQueue();

    container.switchTo(bob);
    await container.read(analyticsServiceProvider.future);
    repository.answer();
    await pumpEventQueue();

    expect(await bob.sentNames(), isEmpty);
  });

  test('on the same account, a setting changed while its service loads is '
      'still tracked', () async {
    alice.loading = Completer();
    await chooseSearchAtTheTop();

    alice.loading!.complete();
    await container.read(analyticsServiceProvider.future);
    await pumpEventQueue();

    expect(await alice.sentNames(), ['display_setting_changed']);
  });

  test('on the same account, a setting changed while the preferences load '
      'is still tracked', () async {
    repository.holdLoads();
    controller().setSearchStyle(ChatListSearchStyle.collapsing);
    await pumpEventQueue();

    repository.answer();
    await container.read(analyticsServiceProvider.future);
    await pumpEventQueue();

    expect(await alice.sentNames(), ['display_setting_changed']);
  });
}
