import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:twake_chat/config/themes.dart';
import 'package:twake_chat/pages/chat/events/message/message_style.dart';

import '../utils/wcag_contrast.dart';
import '../widgets/high_contrast/high_contrast_app.dart';

Future<ThemeData> _build(
  WidgetTester tester,
  Brightness brightness, {
  required bool highContrast,
}) async {
  late ThemeData theme;
  await tester.pumpWidget(
    MediaQuery(
      data: MediaQueryData(highContrast: highContrast),
      child: Builder(
        builder: (context) {
          theme = TwakeThemes.buildTheme(context, brightness);
          return const SizedBox();
        },
      ),
    ),
  );
  return theme;
}

/// The colours of the themes as they were before the high contrast, in the
/// order of [_rolesOf].
const _before = {
  Brightness.light: [
    0xFF0A84FF, 0xFFFFFFFF, 0xFFD3E9FF, 0xFF006BD8, 0xFF7A7781, //
    0xFFFF3347, 0xFFFFFFFF, 0xFFF3F6F9, 0xE6424244, 0xA3424244, //
    0x29424244, 0x1F424244, 0xFFFFFFFF, 0xFF2C3039, 0xFF7BBDFF, //
  ],
  Brightness.dark: [
    0xFF7BBDFF, 0xE6424244, 0xFF55616E, 0xFFBFDFFF, 0xFFC5C7CA, //
    0xFFFF7A87, 0xE6424244, 0xFF2C3039, 0xFFFFFFFF, 0xA3FFFFFF, //
    0x3DFFFFFF, 0x29FFFFFF, 0xFF4E5052, 0xFFF3F6F9, 0xFF0A84FF, //
  ],
};

List<int> _rolesOf(ColorScheme scheme) => [
  for (final color in [
    scheme.primary,
    scheme.onPrimary,
    scheme.primaryContainer,
    scheme.onPrimaryContainer,
    scheme.secondary,
    scheme.error,
    scheme.onError,
    scheme.surface,
    scheme.onSurface,
    scheme.onSurfaceVariant,
    scheme.outline,
    scheme.outlineVariant,
    scheme.surfaceContainerLowest,
    scheme.inverseSurface,
    scheme.inversePrimary,
  ])
    color.toARGB32(),
];

/// The table of the issue, by role of the colour scheme.
Map<String, (Color, int)> _table(ThemeData theme) {
  final scheme = theme.colorScheme;
  final isLight = theme.brightness == Brightness.light;
  int pick(int light, int dark) => isLight ? light : dark;
  return {
    'main background': (scheme.surface, pick(0xFFF3F6F9, 0xFF000000)),
    'secondary surface': (
      scheme.surfaceContainer,
      pick(0xFFFFFFFF, 0xFF121212),
    ),
    'primary text': (scheme.onSurface, pick(0xFF1A1A1C, 0xFFFFFFFF)),
    'secondary text': (scheme.onSurfaceVariant, pick(0xFF4A4A4F, 0xFFD0D0D0)),
    'primary action': (scheme.primary, pick(0xFF0055B8, 0xFF7CC0FF)),
    'text on primary action': (scheme.onPrimary, pick(0xFFFFFFFF, 0xFF000000)),
    'error action': (scheme.error, pick(0xFFB3001B, 0xFFFF8A95)),
    'text on error action': (scheme.onError, pick(0xFFFFFFFF, 0xFF000000)),
    'outline': (scheme.outline, pick(0xFF6B6B70, 0xFF9A9A9F)),
    'divider': (scheme.outlineVariant, pick(0xFF6B6B70, 0xFF9A9A9F)),
  };
}

/// What a page, a card, an own bubble and a selected row are painted with.
Map<String, Color> _backgrounds(ColorScheme scheme) => {
  'the page': scheme.surface,
  'a card': scheme.surfaceContainer,
  'an own bubble': scheme.secondaryContainer,
  'a tonal surface': scheme.primaryContainer,
  'a raised surface': scheme.surfaceContainerHighest,
};

void main() {
  setUpAll(HighContrastApp.registerResponsive);

  for (final brightness in Brightness.values) {
    group('the ${brightness.name} theme', () {
      _offTests(brightness);
      _tableTests(brightness);
      _contrastTests(brightness);
      _mentionTests(brightness);
    });
  }
}

void _offTests(Brightness brightness) {
  testWidgets('is unchanged when the high contrast is off', (tester) async {
    final theme = await _build(tester, brightness, highContrast: false);

    expect(
      theme.extension<TwakeUiColors>(),
      same(
        brightness == Brightness.light
            ? TwakeUiColors.light
            : TwakeUiColors.dark,
      ),
    );
    expect(_rolesOf(theme.colorScheme), _before[brightness]);
  });

  testWidgets('differs by its colours only when it is on', (tester) async {
    final off = await _build(tester, brightness, highContrast: false);
    final on = await _build(tester, brightness, highContrast: true);

    expect(on.colorScheme, isNot(off.colorScheme));
    expect(on.brightness, off.brightness);
    expect(on.appBarTheme.toolbarHeight, off.appBarTheme.toolbarHeight);
    expect(on.textTheme.bodyLarge!.fontSize, off.textTheme.bodyLarge!.fontSize);
  });
}

void _tableTests(Brightness brightness) {
  testWidgets('takes the colours of the table in high contrast', (
    tester,
  ) async {
    final theme = await _build(tester, brightness, highContrast: true);

    for (final MapEntry(key: role, value: (actual, expected)) in _table(
      theme,
    ).entries) {
      expect(actual, Color(expected), reason: role);
    }
  });

  testWidgets('gives the same colours to what reads TwakeUiColors', (
    tester,
  ) async {
    final theme = await _build(tester, brightness, highContrast: true);
    final tw = theme.extension<TwakeUiColors>()!;
    final scheme = theme.colorScheme;

    expect(tw.primary.main, scheme.primary);
    expect(tw.error.main, scheme.error);
    expect(tw.text.primary, scheme.onSurface);
    expect(tw.text.secondary, scheme.onSurfaceVariant);
    expect(tw.background.defaultColor, scheme.surface);
    expect(tw.border.main, scheme.outline);
    expect(theme.textTheme.bodyMedium!.color, scheme.onSurface);
  });
}

void _contrastTests(Brightness brightness) {
  testWidgets('text reads at 4.5:1 in high contrast', (tester) async {
    final theme = await _build(tester, brightness, highContrast: true);
    final scheme = theme.colorScheme;
    final tw = theme.extension<TwakeUiColors>()!;

    _expectRatio(4.5, {
      'primary text': scheme.onSurface,
      'secondary text': scheme.onSurfaceVariant,
      'a link': scheme.primary,
      'an error': scheme.error,
    }, _backgrounds(scheme));
    _expectRatio(
      4.5,
      {'faint text': tw.text.disabled},
      {'the page': scheme.surface, 'a card': scheme.surfaceContainer},
    );
    for (final (text, background) in [
      (scheme.onPrimary, scheme.primary),
      (scheme.onError, scheme.error),
      (scheme.onPrimaryContainer, scheme.primaryContainer),
      (scheme.onErrorContainer, scheme.errorContainer),
      (scheme.onInverseSurface, scheme.inverseSurface),
      (scheme.inversePrimary, scheme.inverseSurface),
    ]) {
      _expectRatio(4.5, {'text on': text}, {'a fill': background});
    }
  });

  testWidgets('controls stand out at 3:1 in high contrast', (tester) async {
    final theme = await _build(tester, brightness, highContrast: true);
    final scheme = theme.colorScheme;

    _expectRatio(3, {
      'an outline': scheme.outline,
      'a divider': scheme.outlineVariant,
      'an icon': theme.iconTheme.color!,
      'an icon button': scheme.onSurfaceVariant,
      'a primary action': scheme.primary,
      'an error action': scheme.error,
    }, _backgrounds(scheme));
  });
}

void _mentionTests(Brightness brightness) {
  testWidgets('a mention reads at 4.5:1 in a bubble in high contrast', (
    tester,
  ) async {
    final theme = await _build(tester, brightness, highContrast: true);
    late BuildContext context;
    await tester.pumpWidget(
      Theme(
        data: theme,
        child: Builder(
          builder: (inner) {
            context = inner;
            return const SizedBox();
          },
        ),
      ),
    );

    for (final own in [true, false]) {
      final pill = TwakeThemes.mentionPillColors(context, own: own);
      for (final isOwnMessage in [true, false]) {
        final bubble = MessageStyle.bubbleColor(context, isOwnMessage);
        _expectRatio(
          4.5,
          {'the name, own: $own': pill.name},
          {'its pill': Color.alphaBlend(pill.block, bubble)},
        );
      }
    }
  });
}

void _expectRatio(
  double least,
  Map<String, Color> foregrounds,
  Map<String, Color> backgrounds,
) {
  for (final MapEntry(key: what, value: color) in foregrounds.entries) {
    for (final MapEntry(key: where, value: under) in backgrounds.entries) {
      expect(
        WcagContrast.ratio(color, under),
        greaterThanOrEqualTo(least),
        reason: '$what on $where: $color on $under',
      );
    }
  }
}
