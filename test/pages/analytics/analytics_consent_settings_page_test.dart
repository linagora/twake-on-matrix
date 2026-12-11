import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:twake_chat/di/global/get_it_initializer.dart';
import 'package:twake_chat/pages/settings_dashboard/settings_personalization/analytics_consent_tile.dart';
import 'package:twake_chat/pages/settings_dashboard/settings_personalization/settings_personalization.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';

import 'support/consent_harness.dart';

void main() {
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
    expect(
      tester
          .widget<Switch>(
            find.descendant(
              of: find.byType(AnalyticsConsentTile),
              matching: find.byType(Switch),
            ),
          )
          .value,
      isTrue,
    );
  });
}
