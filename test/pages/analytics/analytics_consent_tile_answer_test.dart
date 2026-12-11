import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/pages/settings_dashboard/settings_personalization/analytics_consent_tile.dart';

import 'support/consent_harness.dart';

Finder get _switch => find.byType(Switch);

Future<void> _toggle(WidgetTester tester, ConsentHarness harness) async {
  await harness.pump(tester, const Scaffold(body: AnalyticsConsentTile()));
  await tester.pumpAndSettle();
  await tester.tap(_switch);
  await tester.pumpAndSettle();
}

void main() {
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

  testWidgets('turning it off writes a refused consent', (tester) async {
    final harness = ConsentHarness(stored: consent(granted: true));
    await _toggle(tester, harness);

    expect(harness.store.writes.map((c) => c.granted), [false]);
    expect(tester.widget<Switch>(_switch).value, isFalse);
  });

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
}
