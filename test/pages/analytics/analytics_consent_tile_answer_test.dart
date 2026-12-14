import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/di/global/get_it_initializer.dart';
import 'package:twake_chat/pages/settings_dashboard/settings_personalization/analytics_consent_tile.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';
import 'package:twake_chat/widgets/twake_components/twake_toast/twake_toast.dart';

import 'support/consent_harness.dart';

Finder get _switch => find.byType(Switch);

Future<void> _toggle(WidgetTester tester, ConsentHarness harness) async {
  await harness.pump(tester, const Scaffold(body: AnalyticsConsentTile()));
  await tester.pumpAndSettle();
  await tester.tap(_switch);
  await tester.pumpAndSettle();
}

/// Answers offline from a settings page, then leaves it: the toast stays.
Future<void> _failThenLeave(WidgetTester tester, ConsentHarness harness) async {
  harness.store.failWritesWith = Exception('offline');
  await harness.pump(tester, const Scaffold(body: Text('Settings')));
  final navigator = tester.state<NavigatorState>(find.byType(Navigator));
  navigator.push(
    MaterialPageRoute<void>(
      builder: (_) => const Scaffold(body: AnalyticsConsentTile()),
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(_switch);
  await tester.pumpAndSettle();
  navigator.pop();
  await tester.pumpAndSettle();
  expect(find.byType(AnalyticsConsentTile), findsNothing);
  expect(find.text('Retry'), findsOneWidget);
}

void main() {
  setUpAll(() {
    if (!getIt.isRegistered<ResponsiveUtils>()) {
      getIt.registerSingleton(ResponsiveUtils());
    }
  });
  _turningItOn();
  _turningItOff();
  _failedAnswers();
  _retries();
}

void _turningItOn() {
  testWidgets('turning it on writes a granted consent', (tester) async {
    final harness = ConsentHarness(stored: consent(granted: false));
    await _toggle(tester, harness);

    expect(harness.store.writes.map((c) => c.granted), [true]);
    expect(tester.widget<Switch>(_switch).value, isTrue);
    await harness.service.flush(); // a yes queues an event and its timer
  });

  testWidgets('turning it on tells the settings if this week was not told', (
    tester,
  ) async {
    final harness = ConsentHarness(stored: consent(granted: false));
    await _toggle(tester, harness);
    await harness.service.flush();

    expect(harness.snapshots, hasLength(1));
    expect(harness.snapshots.single['searchStyle'], 'collapsing');
  });

  testWidgets('turning it on does not tell a week already told', (
    tester,
  ) async {
    final harness = ConsentHarness(
      stored: consent(granted: false),
      snapshotWeek: '2026-W50',
    );
    await _toggle(tester, harness);
    await harness.service.flush();

    expect(harness.snapshots, isEmpty);
  });
}

void _turningItOff() {
  testWidgets('turning it off writes a refused consent', (tester) async {
    final harness = ConsentHarness(stored: consent(granted: true));
    await _toggle(tester, harness);

    expect(harness.store.writes.map((c) => c.granted), [false]);
    expect(tester.widget<Switch>(_switch).value, isFalse);
  });
}

void _failedAnswers() {
  testWidgets('a yes that cannot be saved leaves the switch off', (
    tester,
  ) async {
    final harness = ConsentHarness(stored: consent(granted: false))
      ..store.failWritesWith = Exception('offline');
    await _toggle(tester, harness);

    expect(tester.takeException(), isNull);
    expect(tester.widget<Switch>(_switch).value, isFalse);
    expect(harness.service.granted, isFalse);
    expect(harness.sender.batches, isEmpty);
  });

  testWidgets('a no that cannot be saved leaves the switch on, as stored', (
    tester,
  ) async {
    final harness = ConsentHarness(stored: consent(granted: true))
      ..store.failWritesWith = Exception('offline');
    await _toggle(tester, harness);

    expect(tester.takeException(), isNull);
    expect(tester.widget<Switch>(_switch).value, isTrue);
    expect(harness.store.stored!.granted, isTrue);
  });

  testWidgets(
    'a yes that cannot be saved says so in the app toast, with a retry',
    (tester) async {
      final harness = ConsentHarness(stored: consent(granted: false))
        ..store.failWritesWith = Exception('offline');
      await _toggle(tester, harness);

      expect(
        find.widgetWithText(
          TwakeToast,
          'Your choice could not be saved. Try again.',
        ),
        findsOneWidget,
      );
      expect(find.widgetWithText(TwakeToast, 'Retry'), findsOneWidget);
    },
  );
}

void _retries() {
  testWidgets('the retry of the toast answers again', (tester) async {
    final harness = ConsentHarness(stored: consent(granted: false))
      ..store.failWritesWith = Exception('offline');
    await _toggle(tester, harness);
    harness.store.failWritesWith = null;

    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();

    expect(harness.store.writes.map((c) => c.granted), [true]);
    expect(tester.widget<Switch>(_switch).value, isTrue);
    await harness.service.flush();
  });

  for (final granted in [true, false]) {
    testWidgets(
      'the retry saves a ${granted ? 'yes' : 'no'} after the user left the page',
      (tester) async {
        final harness = ConsentHarness(stored: consent(granted: !granted));
        await _failThenLeave(tester, harness);
        harness.store.failWritesWith = null;

        await tester.tap(find.text('Retry'));
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(harness.store.writes.map((c) => c.granted), [granted]);
        expect(harness.service.granted, granted);
        await harness.service.flush();
      },
    );
  }

  testWidgets('a retry that fails again after the user left does not crash', (
    tester,
  ) async {
    final harness = ConsentHarness(stored: consent(granted: false));
    await _failThenLeave(tester, harness);

    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(harness.service.granted, isFalse);
  });
}
