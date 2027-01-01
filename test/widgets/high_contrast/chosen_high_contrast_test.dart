import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:twake_chat/config/setting_keys.dart';
import 'package:twake_chat/domain/personalization/display_preferences.dart';
import 'package:twake_chat/providers/personalization/display_preferences_controller.dart';
import 'package:twake_chat/widgets/theme_builder.dart';

import 'high_contrast_app.dart';

const _lightText = Color(0xFF1A1A1C);

void main() {
  setUpAll(HighContrastApp.registerResponsive);

  for (final (stored, system, effective) in [
    (null, false, false),
    (null, true, true),
    ('true', false, true),
    ('true', true, true),
    ('false', false, false),
    ('false', true, false),
    ('from-the-future', true, true),
  ]) {
    testWidgets('stored: $stored, asked by the system: $system, '
        'so high contrast is $effective', (tester) async {
      final app = HighContrastApp(tester)..systemAsksForHighContrast(system);

      await app.start(
        stored: {if (stored != null) SettingKeys.highContrast: stored},
      );

      expect(app.isHighContrast, effective);
      expect(app.theme.colorScheme.onSurface == _lightText, effective);
    });
  }

  _systemChangeTests();
  _choiceTests();
  _brightnessTests();
}

void _systemChangeTests() {
  testWidgets('never chosen: follows the system while the app runs', (
    tester,
  ) async {
    final app = HighContrastApp(tester)..systemAsksForHighContrast(false);
    await app.start();

    for (final asks in [true, false]) {
      app.systemAsksForHighContrast(asks);
      await app.settle();

      expect(app.isHighContrast, asks);
      expect(app.theme.colorScheme.onSurface == _lightText, asks);
    }
  });

  for (final chosen in [true, false]) {
    testWidgets('chosen $chosen: a change of the system changes nothing', (
      tester,
    ) async {
      final app = HighContrastApp(tester)..systemAsksForHighContrast(chosen);
      await app.start(stored: {SettingKeys.highContrast: '$chosen'});

      app.systemAsksForHighContrast(!chosen);
      await app.settle();

      expect(app.isHighContrast, chosen);
      expect(app.theme.colorScheme.onSurface == _lightText, chosen);
    });
  }
}

void _choiceTests() {
  for (final chosen in [true, false]) {
    testWidgets('choosing $chosen applies at once and is kept after a '
        'restart, against the system', (tester) async {
      final app = HighContrastApp(tester)..systemAsksForHighContrast(!chosen);
      await app.start();
      expect(app.isHighContrast, !chosen);

      await app.choose(chosen);
      expect(app.isHighContrast, chosen);

      await app.restart();
      expect(app.isHighContrast, chosen);
    });
  }

  testWidgets('another display choice leaves it unset', (tester) async {
    final app = HighContrastApp(tester)..systemAsksForHighContrast(true);
    await app.start();

    app.container
        .read(displayPreferencesControllerProvider.notifier)
        .setTextSize(TextSize.large);
    await app.settle();

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(SettingKeys.textSize), 'large');
    expect(prefs.containsKey(SettingKeys.highContrast), isFalse);
    expect(app.isHighContrast, isTrue);
  });
}

void _brightnessTests() {
  for (final (mode, tokens, text) in [
    (ThemeMode.light, TwakeUiColors.light, _lightText),
    (ThemeMode.dark, TwakeUiColors.dark, Colors.white),
  ]) {
    testWidgets('the ${mode.name} theme keeps its brightness, and gets its '
        'own colours back once off', (tester) async {
      final app = HighContrastApp(tester);
      await app.start(
        stored: {
          ThemeBuilder.defaultThemeModeSettingsKey: mode.name,
          SettingKeys.highContrast: 'true',
        },
      );
      expect(app.theme.brightness.name, mode.name);
      expect(app.theme.colorScheme.onSurface, text);
      expect(app.theme.extension<TwakeUiColors>(), isNot(same(tokens)));

      await app.choose(false);

      expect(app.theme.brightness.name, mode.name);
      expect(app.theme.extension<TwakeUiColors>(), same(tokens));
    });
  }

  testWidgets('follows the system from light to dark', (tester) async {
    final app = HighContrastApp(tester);
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    await app.start(stored: {SettingKeys.highContrast: 'true'});
    expect(app.theme.colorScheme.onSurface, _lightText);

    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    await app.settle();

    expect(app.theme.colorScheme.surface, Colors.black);
    expect(app.theme.colorScheme.onSurface, Colors.white);
  });
}
