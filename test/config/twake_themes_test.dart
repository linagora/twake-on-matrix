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
  _containerMixTests();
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

// The container colours are the token blended on the paper; pinned on the
// values the app shows today (±1 per channel: alphaBlend rounds).
void _containerMixTests() {
  for (final (name, brightness, mixes) in [
    (
      'light',
      Brightness.light,
      [0xD2E9FF, 0xE2F0FF, 0xE0F7F4, 0xFFE7E9, 0xF7F7F8],
    ),
    (
      'dark',
      Brightness.dark,
      [0x55616E, 0x535D67, 0x4E6264, 0x635558, 0x5C5E60],
    ),
  ]) {
    testWidgets('the $name container colours keep their values', (
      tester,
    ) async {
      final s = (await _build(tester, brightness)).colorScheme;

      final actual = [
        s.primaryContainer,
        s.secondaryContainer,
        s.tertiaryContainer,
        s.errorContainer,
        s.surfaceContainerHighest,
      ];
      for (var i = 0; i < actual.length; i++) {
        _expectWithinOne(actual[i], 0xFF000000 | mixes[i]);
      }
    });
  }
}

void _expectWithinOne(Color actual, int expected) {
  final want = Color(expected);
  for (final (channel, a, w) in [
    ('red', actual.r, want.r),
    ('green', actual.g, want.g),
    ('blue', actual.b, want.b),
  ]) {
    expect(
      (a * 255 - w * 255).abs(),
      lessThanOrEqualTo(1.0 + 1e-6),
      reason: '$channel of $actual, expected $want',
    );
  }
  expect(actual.a, 1.0);
}
