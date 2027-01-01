import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:twake_chat/config/setting_keys.dart';
import 'package:twake_chat/pages/settings_dashboard/settings_personalization/high_contrast_tile.dart';
import 'package:twake_chat/pages/settings_dashboard/settings_personalization/settings_personalization.dart';

import '../../../widgets/high_contrast/high_contrast_app.dart';

final _tile = find.byType(HighContrastTile);

/// Settings › Personalization, tall enough to hold every option.
Future<HighContrastApp> _pump(
  WidgetTester tester, {
  Map<String, Object> stored = const {},
  bool system = false,
  double width = 390,
}) async {
  tester.view.physicalSize = Size(width, 6000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final app = HighContrastApp(tester)..systemAsksForHighContrast(system);
  await app.start(stored: stored, page: const SettingsPersonalization());
  return app;
}

void _expectAnnounced(WidgetTester tester, {required bool on}) => expect(
  tester.getSemantics(find.text('High contrast')),
  isSemantics(
    label: 'High contrast',
    hasToggledState: true,
    isToggled: on,
    hasEnabledState: true,
    isEnabled: true,
    hasTapAction: true,
  ),
);

Future<String?> _stored() async =>
    (await SharedPreferences.getInstance()).getString(SettingKeys.highContrast);

void main() {
  setUpAll(HighContrastApp.registerResponsive);

  for (final width in [390.0, 1200.0]) {
    testWidgets('is under « Accessibility », after the other choices, on a '
        'screen of $width', (tester) async {
      await _pump(tester, width: width);

      final title = tester.getRect(find.text('Accessibility'));
      final lastChoice = tester.getRect(
        find.byKey(const ValueKey('option-text-size-large')),
      );
      expect(title.top, greaterThan(lastChoice.bottom));
      expect(tester.getRect(_tile).top, greaterThan(title.bottom));
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('a tap turns it on and off at once, and is kept', (tester) async {
    final app = await _pump(tester);
    _expectAnnounced(tester, on: false);
    expect(await _stored(), isNull);

    for (final on in [true, false]) {
      await tester.tap(_tile);
      await app.settle();

      _expectAnnounced(tester, on: on);
      expect(app.isHighContrast, on);
      expect(await _stored(), '$on');
    }
  });

  testWidgets('never chosen: shows what the system asks, live', (tester) async {
    final app = await _pump(tester, system: true);
    _expectAnnounced(tester, on: true);

    app.systemAsksForHighContrast(false);
    await app.settle();

    _expectAnnounced(tester, on: false);
    expect(await _stored(), isNull);
  });

  testWidgets('a tap turns off what the system asks for', (tester) async {
    final app = await _pump(tester, system: true);

    await tester.tap(_tile);
    await app.settle();

    _expectAnnounced(tester, on: false);
    expect(await _stored(), 'false');
  });

  testWidgets('fits on a phone with large text', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    await _pump(tester, stored: {SettingKeys.highContrast: 'true'});

    await tester.ensureVisible(_tile);
    expect(tester.getRect(_tile).right, lessThanOrEqualTo(390));
  });
}
