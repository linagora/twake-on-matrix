import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/domain/analytics/analytics_tracker.dart';
import 'package:twake_chat/providers/analytics/analytics_providers.dart';

import 'support/measured_accounts.dart';

/// The tracker of the screens, after the user switched account.
void main() {
  late MeasuredAccount alice;
  late MeasuredAccount bob;
  late ProviderContainer container;

  setUp(() async {
    alice = MeasuredAccount('@alice:example.com');
    bob = MeasuredAccount('@bob:example.com')..loading = Completer();
    container = containerOf([alice, bob]);
    await container.read(analyticsServiceProvider.future);
    expect(container.read(analyticsTrackerProvider), same(alice.service));
  });

  Future<void> expectAliceHeardNothing() async {
    container.read(analyticsTrackerProvider).track('after the switch');
    expect(await alice.sentNames(), isEmpty);
  }

  test('while the service of the new account loads, nothing is tracked '
      'for the former one', () async {
    container.switchTo(bob);
    await pumpEventQueue();

    expect(container.read(analyticsTrackerProvider), isA<NoAnalyticsTracker>());
    await expectAliceHeardNothing();
  });

  test('when the service of the new account failed, nothing is tracked '
      'for the former one', () async {
    container.switchTo(bob);
    final failed = container
        .read(analyticsServiceProvider.future)
        .then<Object?>((_) => null, onError: (Object e) => e);
    bob.loading!.completeError(Exception('well-known unreachable'));
    expect(await failed, isException);

    expect(container.read(analyticsTrackerProvider), isA<NoAnalyticsTracker>());
    await expectAliceHeardNothing();
  });

  test(
    'once the service of the new account is ready, it is the tracker',
    () async {
      container.switchTo(bob);
      bob.loading!.complete();
      await container.read(analyticsServiceProvider.future);

      expect(container.read(analyticsTrackerProvider), same(bob.service));
    },
  );
}
