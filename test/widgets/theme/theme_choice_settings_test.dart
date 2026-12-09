import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:linagora_design_flutter/style/linagora_text_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:twake_chat/di/global/get_it_initializer.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/settings_dashboard/settings_personalization/settings_personalization.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';
import 'package:twake_chat/widgets/theme_builder.dart';

import '../../utils/option_card_semantics.dart';

// Settings › Personalization, « Theme »: System / Light / Dark like the React
// app (AppearanceSettings). The choice is the ThemeMode of the app and is
// kept on the device under `theme_mode`.

ValueKey<String> _card(String choice) => ValueKey('option-theme-$choice');

const _choices = ['system', 'light', 'dark'];

/// The page under the same ThemeBuilder as the app. Returns what the app's
/// MaterialApp holds as themeMode.
Future<ThemeMode Function()> _pump(
  WidgetTester tester, {
  Map<String, Object> stored = const {},
  Size size = const Size(390, 6000),
}) async {
  SharedPreferences.setMockInitialValues(stored);
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      child: ThemeBuilder(
        builder: (context, themeMode, primaryColor) => MaterialApp(
          themeMode: themeMode,
          theme: ThemeData(extensions: [LinagoraTextThemeExtension.material()]),
          darkTheme: ThemeData(
            brightness: Brightness.dark,
            extensions: [LinagoraTextThemeExtension.material()],
          ),
          locale: const Locale('en'),
          localizationsDelegates: L10n.localizationsDelegates,
          supportedLocales: L10n.supportedLocales,
          home: const SettingsPersonalization(),
        ),
      ),
    ),
  );
  await _settle(tester);
  return () => tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode!;
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 4; i++) {
    await tester.pump(const Duration(milliseconds: 250));
  }
}

Future<void> _tap(WidgetTester tester, String choice) async {
  await tester.ensureVisible(find.byKey(_card(choice)));
  await tester.pump();
  await tester.tap(find.byKey(_card(choice)));
  await _settle(tester);
}

bool _chosen(WidgetTester tester, String choice) =>
    isAnnouncedAsChosen(tester, find.byKey(_card(choice)));

void _expectOnlyChosen(WidgetTester tester, String chosen) {
  for (final choice in _choices) {
    expect(_chosen(tester, choice), choice == chosen, reason: choice);
  }
}

void main() {
  setUpAll(() {
    if (!getIt.isRegistered<ResponsiveUtils>()) {
      getIt.registerSingleton(ResponsiveUtils());
    }
  });

  for (final (name, size) in [
    ('a phone', const Size(390, 6000)),
    ('a wide screen', const Size(1200, 6000)),
  ]) {
    group('Settings › Personalization, the theme, on $name', () {
      testWidgets('has a « Theme » section with System, Light and Dark', (
        tester,
      ) async {
        await _pump(tester, size: size);

        expect(find.text('Theme'), findsOneWidget);
        for (final (choice, word) in [
          ('system', 'system'),
          ('light', 'light'),
          ('dark', 'dark'),
        ]) {
          expect(
            find.descendant(
              of: find.byKey(_card(choice)),
              matching: find.textContaining(RegExp(word, caseSensitive: false)),
            ),
            findsWidgets,
            reason: choice,
          );
        }
        expect(tester.takeException(), isNull);
      });

      testWidgets('comes first, above the density', (tester) async {
        await _pump(tester, size: size);

        final theme = tester.getRect(find.byKey(_card('system'))).top;
        final density = tester
            .getRect(find.byKey(const ValueKey('option-density-comfortable')))
            .top;
        expect(theme, lessThan(density));
      });

      testWidgets('a device never asked follows the system, shown as chosen', (
        tester,
      ) async {
        final themeMode = await _pump(tester, size: size);

        expect(themeMode(), ThemeMode.system);
        _expectOnlyChosen(tester, 'system');
      });

      for (final choice in ['light', 'dark']) {
        testWidgets('shows the $choice theme the device stored as chosen', (
          tester,
        ) async {
          final themeMode = await _pump(
            tester,
            size: size,
            stored: {'theme_mode': choice},
          );

          expect(themeMode().name, choice);
          _expectOnlyChosen(tester, choice);
        });

        testWidgets('a tap on « $choice » applies it at once and keeps it on '
            'the device', (tester) async {
          final themeMode = await _pump(tester, size: size);

          await _tap(tester, choice);

          expect(themeMode().name, choice);
          _expectOnlyChosen(tester, choice);
          final prefs = await SharedPreferences.getInstance();
          expect(prefs.getString('theme_mode'), choice);
        });
      }

      testWidgets('a choice can be taken back to the system', (tester) async {
        final themeMode = await _pump(
          tester,
          size: size,
          stored: {'theme_mode': 'dark'},
        );

        await _tap(tester, 'system');

        expect(themeMode(), ThemeMode.system);
        _expectOnlyChosen(tester, 'system');
        final prefs = await SharedPreferences.getInstance();
        expect(prefs.getString('theme_mode'), 'system');
      });

      testWidgets('an unknown stored value falls back to the system', (
        tester,
      ) async {
        final themeMode = await _pump(
          tester,
          size: size,
          stored: {'theme_mode': 'sepia'},
        );

        expect(themeMode(), ThemeMode.system);
        _expectOnlyChosen(tester, 'system');
      });
    });
  }
}
