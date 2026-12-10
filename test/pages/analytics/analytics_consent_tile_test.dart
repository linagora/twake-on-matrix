import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:twake_chat/di/global/get_it_initializer.dart';
import 'package:twake_chat/pages/settings_dashboard/settings_personalization/analytics_consent_tile.dart';
import 'package:twake_chat/pages/settings_dashboard/settings_personalization/settings_personalization.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';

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

  testWidgets('turning it on writes a granted consent', (tester) async {
    final harness = ConsentHarness(stored: consent(granted: false));
    await _pumpTile(tester, harness);

    await tester.tap(_switch);
    await tester.pumpAndSettle();

    expect(harness.store.writes.map((c) => c.granted), [true]);
    expect(tester.widget<Switch>(_switch).value, isTrue);
    await harness.service.flush(); // a yes queues an event and its timer
  });

  testWidgets('turning it off writes a refused consent', (tester) async {
    final harness = ConsentHarness(stored: consent(granted: true));
    await _pumpTile(tester, harness);

    await tester.tap(_switch);
    await tester.pumpAndSettle();

    expect(harness.store.writes.map((c) => c.granted), [false]);
    expect(tester.widget<Switch>(_switch).value, isFalse);
  });

  testWidgets('without a side service the switch is hidden', (tester) async {
    await _pumpTile(tester, ConsentHarness(hasSideService: false));

    expect(find.text('Usage measurement'), findsNothing);
    expect(_switch, findsNothing);
  });

  testWidgets('in French the switch speaks French', (tester) async {
    await _pumpTile(
      tester,
      ConsentHarness(
        stored: consent(granted: true),
        locale: const Locale('fr'),
      ),
    );

    expect(find.text("Mesure d'usage"), findsOneWidget);
  });

  testWidgets('Settings › Personalization ends with the switch on', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    if (!getIt.isRegistered<ResponsiveUtils>()) {
      getIt.registerSingleton(ResponsiveUtils());
    }
    final harness = ConsentHarness(stored: consent(granted: true));
    await harness.pump(
      tester,
      const SettingsPersonalization(),
      size: const Size(390, 2400),
    );
    await tester.pumpAndSettle();

    expect(find.text('Usage measurement'), findsOneWidget);
    await expectLater(
      find.byType(SettingsPersonalization),
      matchesGoldenFile(
        'goldens/settings_personalization_consent_on_light.png',
      ),
    );
  });
}
