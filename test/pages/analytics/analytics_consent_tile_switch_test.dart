import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/di/global/get_it_initializer.dart';
import 'package:twake_chat/pages/settings_dashboard/settings_personalization/analytics_consent_tile.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';

import 'support/consent_harness.dart';

/// Account A answers a yes that fails: the toast offers a retry. Returns B,
/// which was not asked, with the tile still on screen.
Future<ConsentHarness> _failedYes(WidgetTester tester, ConsentHarness a) async {
  a.store.failWritesWith = Exception('offline');
  await a.pump(tester, const Scaffold(body: AnalyticsConsentTile()));
  await tester.pumpAndSettle();
  await tester.tap(find.byType(Switch));
  await tester.pumpAndSettle();
  expect(find.text('Retry'), findsOneWidget);
  a.store.failWritesWith = null;
  return ConsentHarness(
    stored: consent(granted: false),
    userId: '@other:example.com',
  );
}

Future<void> _retry(WidgetTester tester) async {
  await tester.tap(find.text('Retry'));
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() {
    if (!getIt.isRegistered<ResponsiveUtils>()) {
      getIt.registerSingleton(ResponsiveUtils());
    }
  });

  testWidgets(
    'a retry after an account switch is dropped, nothing is written',
    (tester) async {
      final a = ConsentHarness(stored: consent(granted: false));
      final b = await _failedYes(tester, a);
      await a.switchTo(tester, b);

      await _retry(tester);

      expect(tester.takeException(), isNull);
      expect(b.store.writes, isEmpty);
      expect(b.sender.batches, isEmpty);
      expect(a.store.writes, isEmpty);
    },
  );

  testWidgets('a retry after switching away and back answers for the account', (
    tester,
  ) async {
    final a = ConsentHarness(stored: consent(granted: false));
    final b = await _failedYes(tester, a);
    await a.switchTo(tester, b);
    await b.switchTo(tester, a);

    await _retry(tester);

    expect(a.store.writes.map((c) => c.granted), [true]);
    expect(b.store.writes, isEmpty);
    await a.service.flush();
  });
}
