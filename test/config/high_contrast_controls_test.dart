import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../utils/wcag_contrast.dart';
import '../widgets/high_contrast/high_contrast_app.dart';
import '../widgets/high_contrast/high_contrast_cues_app.dart';

const _off = <WidgetState>{};
const _on = {WidgetState.selected};
const _focused = {WidgetState.focused};

/// The controls that the theme alone reaches.
void main() {
  setUpAll(HighContrastApp.registerResponsive);

  for (final brightness in Brightness.values) {
    group('in the ${brightness.name} high contrast', () {
      _switchTests(brightness);
      _chipTest(brightness);
      _focusTest(brightness);
      _railTest(brightness);
    });
  }
  for (final brightness in Brightness.values) {
    testWidgets('the ${brightness.name} controls are unchanged when off', (
      tester,
    ) async {
      final theme = await _themeOf(
        tester,
        CuesLook(brightness, highContrast: false),
      );
      final switches = theme.switchTheme;

      expect(switches.trackOutlineColor!.resolve(_off), Colors.transparent);
      expect(switches.trackOutlineColor!.resolve(_on), Colors.transparent);
      expect(theme.getAdaptation<SwitchThemeData>(), isNull);
      expect(theme.navigationRailTheme.indicatorShape, isNull);
      expect(theme.filledButtonTheme.style, isNull);
      for (final style in _buttonStyles(theme)) {
        expect(style.side, isNull);
      }
    });
  }
}

Future<ThemeData> _themeOf(WidgetTester tester, CuesLook look) async {
  final app = CuesApp(tester);
  await app.pump(look, const SizedBox());
  return Theme.of(app.context);
}

List<ButtonStyle> _buttonStyles(ThemeData theme) => [
  theme.textButtonTheme.style!,
  theme.outlinedButtonTheme.style!,
  theme.elevatedButtonTheme.style!,
  theme.iconButtonTheme.style!,
];

void _expectStandsOut(Color color, Iterable<Color> neighbours, String what) {
  for (final neighbour in neighbours) {
    expect(
      WcagContrast.ratio(color, neighbour),
      greaterThanOrEqualTo(3),
      reason: '$what: $color on $neighbour',
    );
  }
}

void _switchTests(Brightness brightness) {
  testWidgets('a switch shows its edge and its thumb, on or off', (
    tester,
  ) async {
    final theme = await _themeOf(tester, CuesLook(brightness));
    final scheme = theme.colorScheme;
    final switches = theme.switchTheme;

    for (final states in [_off, _on]) {
      final track = switches.trackColor!.resolve(states)!;
      _expectStandsOut(switches.trackOutlineColor!.resolve(states)!, [
        scheme.surface,
        scheme.surfaceContainer,
      ], 'the edge, $states');
      _expectStandsOut(switches.thumbColor!.resolve(states)!, [
        track,
      ], 'the thumb, $states');
    }
  });

  testWidgets('Switch.adaptive keeps those colours on iOS', (tester) async {
    final theme = await _themeOf(
      tester,
      CuesLook(brightness, platform: TargetPlatform.iOS),
    );

    expect(
      theme.getAdaptation<SwitchThemeData>()!.adapt(theme, theme.switchTheme),
      same(theme.switchTheme),
    );
  });
}

void _chipTest(Brightness brightness) {
  testWidgets('a chip shows its edge', (tester) async {
    final theme = await _themeOf(tester, CuesLook(brightness));
    final chip = theme.chipTheme;

    _expectStandsOut(chip.side!.color, [
      chip.backgroundColor!,
      theme.colorScheme.surface,
      theme.colorScheme.surfaceContainer,
    ], 'the edge');
  });
}

void _focusTest(Brightness brightness) {
  testWidgets('a button with the focus of a keyboard has a ring', (
    tester,
  ) async {
    final theme = await _themeOf(tester, CuesLook(brightness));

    for (final style in [
      ..._buttonStyles(theme),
      theme.filledButtonTheme.style!,
    ]) {
      final ring = style.side!.resolve(_focused)!;
      expect(style.side!.resolve(_off), isNull);
      expect(ring.width, 3);
      expect(ring.strokeInset, closeTo(-2, 0.001), reason: 'the gap');
      _expectStandsOut(ring.color, [
        theme.colorScheme.surface,
        theme.colorScheme.surfaceContainer,
      ], 'the ring');
    }
  });
}

void _railTest(Brightness brightness) {
  testWidgets('the selected tab of the rail has an outline', (tester) async {
    final theme = await _themeOf(tester, CuesLook(brightness));
    final shape = theme.navigationRailTheme.indicatorShape! as StadiumBorder;

    expect(shape.side.width, 2);
    _expectStandsOut(shape.side.color, [
      theme.colorScheme.surface,
    ], 'the outline');
  });
}
