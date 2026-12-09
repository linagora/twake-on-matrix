import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:twake_chat/config/themes.dart';
import 'package:twake_chat/di/global/get_it_initializer.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';

// The colours of the app come from Twake Space Chat (React): the light and
// the dark `TwakeUiColors`. Each ThemeData carries the tokens of its mode.

/// Builds the theme through a real context, as the app does.
Future<ThemeData> _build(WidgetTester tester, Brightness brightness) async {
  late ThemeData theme;
  await tester.pumpWidget(
    MaterialApp(
      home: Builder(
        builder: (context) {
          theme = TwakeThemes.buildTheme(context, brightness);
          return const SizedBox();
        },
      ),
    ),
  );
  return theme;
}

/// The two themes the app hands to its MaterialApp.
Future<({ThemeData light, ThemeData dark})> _buildBoth(
  WidgetTester tester,
) async {
  late ({ThemeData light, ThemeData dark}) themes;
  await tester.pumpWidget(
    MaterialApp(
      home: Builder(
        builder: (context) {
          themes = TwakeThemes.buildThemes(context);
          return const SizedBox();
        },
      ),
    ),
  );
  return themes;
}

void main() {
  setUpAll(() {
    if (!getIt.isRegistered<ResponsiveUtils>()) {
      getIt.registerSingleton(ResponsiveUtils());
    }
  });

  for (final (name, brightness, tokens) in [
    ('light', Brightness.light, TwakeUiColors.light),
    ('dark', Brightness.dark, TwakeUiColors.dark),
  ]) {
    group('the $name theme', () {
      _modeTests(name, brightness, tokens);
      _modeColourTests(brightness, tokens);
    });
  }

  _lightVersusDarkTests();
  _pairTests();
}

void _modeTests(String name, Brightness brightness, TwakeUiColors tokens) {
  testWidgets('is $name', (tester) async {
    final theme = await _build(tester, brightness);

    expect(theme.brightness, brightness);
    expect(theme.colorScheme.brightness, brightness);
  });

  testWidgets('carries the Twake UI colours of the $name mode', (tester) async {
    final theme = await _build(tester, brightness);

    final carried = theme.extension<TwakeUiColors>();
    expect(carried, isNotNull);
    expect(carried!.primary.main, tokens.primary.main);
    expect(carried.background.paper, tokens.background.paper);
    expect(carried.background.defaultColor, tokens.background.defaultColor);
    expect(carried.text.primary, tokens.text.primary);
    expect(carried.error.main, tokens.error.main);
    expect(carried.divider, tokens.divider);
  });
}

void _modeColourTests(Brightness brightness, TwakeUiColors tokens) {
  testWidgets('paints the scaffold with background.paper', (tester) async {
    final theme = await _build(tester, brightness);

    expect(theme.scaffoldBackgroundColor, tokens.background.paper);
  });

  testWidgets('maps the colour scheme on the tokens: primary, surface, '
      'surfaceContainerLowest, text on surface, error', (tester) async {
    final scheme = (await _build(tester, brightness)).colorScheme;

    expect(scheme.primary, tokens.primary.main);
    expect(scheme.surface, tokens.background.defaultColor);
    expect(scheme.surfaceContainerLowest, tokens.background.paper);
    expect(scheme.onSurface, tokens.text.primary);
    expect(scheme.error, tokens.error.main);
  });

  testWidgets('the page background of the app is background.default', (
    tester,
  ) async {
    final theme = await _build(tester, brightness);
    late Color background;
    await tester.pumpWidget(
      MaterialApp(
        theme: theme,
        home: Builder(
          builder: (context) {
            background = TwakeThemes.backgroundColor(context);
            return const SizedBox();
          },
        ),
      ),
    );
    // The theme animates from the one built before: read the last frame.
    await tester.pumpAndSettle();

    expect(background, tokens.background.defaultColor);
  });
}

void _lightVersusDarkTests() {
  testWidgets('the light and the dark themes do not paint the same', (
    tester,
  ) async {
    final light = await _build(tester, Brightness.light);
    final dark = await _build(tester, Brightness.dark);

    expect(light.scaffoldBackgroundColor, isNot(dark.scaffoldBackgroundColor));
    expect(light.colorScheme.onSurface, isNot(dark.colorScheme.onSurface));
  });
}

// Bug: the app handed `Brightness.light` as its darkTheme, so the dark mode
// never showed. The pair the MaterialApp receives is one function, so that
// this can be pinned without the whole app.
void _pairTests() {
  group('the pair of themes handed to the MaterialApp', () {
    testWidgets('theme is light, darkTheme is dark', (tester) async {
      final themes = await _buildBoth(tester);

      expect(themes.light.brightness, Brightness.light);
      expect(themes.dark.brightness, Brightness.dark);
    });

    testWidgets('each carries the tokens of its mode', (tester) async {
      final themes = await _buildBoth(tester);

      expect(
        themes.light.extension<TwakeUiColors>()!.background.paper,
        TwakeUiColors.light.background.paper,
      );
      expect(
        themes.dark.extension<TwakeUiColors>()!.background.paper,
        TwakeUiColors.dark.background.paper,
      );
    });
  });
}
