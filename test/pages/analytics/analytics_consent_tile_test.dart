import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/pages/settings_dashboard/settings_personalization/analytics_consent_tile.dart';

import 'support/consent_harness.dart';

Finder get _switch => find.byType(Switch);

Future<void> _pumpTile(WidgetTester tester, ConsentHarness harness) async {
  await harness.pump(tester, const Scaffold(body: AnalyticsConsentTile()));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('the switch shows the measurement is on when it was allowed', (
    tester,
  ) async {
    await _pumpTile(tester, ConsentHarness(stored: consent(granted: true)));

    expect(find.text('Usage measurement'), findsOneWidget);
    expect(tester.widget<Switch>(_switch).value, isTrue);
  });

  testWidgets('the switch is off when it was refused', (tester) async {
    await _pumpTile(tester, ConsentHarness(stored: consent(granted: false)));

    expect(tester.widget<Switch>(_switch).value, isFalse);
  });

  testWidgets('the switch is off while the user was never asked', (
    tester,
  ) async {
    await _pumpTile(tester, ConsentHarness());

    expect(tester.widget<Switch>(_switch).value, isFalse);
  });

  testWidgets('without a side service the switch is hidden', (tester) async {
    await _pumpTile(tester, ConsentHarness(hasSideService: false));

    expect(find.text('Usage measurement'), findsNothing);
    expect(_switch, findsNothing);
  });
}
