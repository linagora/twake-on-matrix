// Code tokens read on the code block in both modes: brown-paper on the light block
// (text.primary at 6 % over the bubble), a11y-dark on an opaque dark block.
import 'package:flutter/material.dart';
import 'package:flutter_highlight/themes/a11y-dark.dart';
import 'package:flutter_highlight/themes/brown-paper.dart';
import 'package:flutter_matrix_html/flutter_html.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart'
    show TwakeUiColors;
import 'package:matrix/matrix.dart';
import 'package:provider/provider.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/chat/events/html_message.dart';
import 'package:twake_chat/widgets/matrix.dart';

import '../../../fake_client.dart';
import '../../../utils/app_theme.dart';

class _FakeMatrixState extends Fake implements MatrixState {
  _FakeMatrixState(this.client);

  @override
  final Client client;

  @override
  String toString({DiagnosticLevel minLevel = DiagnosticLevel.info}) =>
      '_FakeMatrixState';
}

Future<void> _pump(WidgetTester tester, Room room, ThemeData theme) =>
    tester.pumpWidget(
      MaterialApp(
        theme: theme,
        localizationsDelegates: L10n.localizationsDelegates,
        supportedLocales: L10n.supportedLocales,
        home: Provider<MatrixState>.value(
          value: _FakeMatrixState(room.client),
          child: Scaffold(
            body: HtmlMessage(
              html: '<pre><code class="language-dart">var a = 1;</code></pre>',
              room: room,
              linkStyle: const TextStyle(color: Colors.blue),
            ),
          ),
        ),
      ),
    );

double _contrast(Color a, Color b) {
  final l1 = a.computeLuminance(), l2 = b.computeLuminance();
  final hi = l1 > l2 ? l1 : l2, lo = l1 > l2 ? l2 : l1;
  return (hi + 0.05) / (lo + 0.05);
}

Html _htmlOf(WidgetTester tester) => tester.widget<Html>(find.byType(Html));

const _minContrast = 4.5;

bool _isCheckedToken(MapEntry<String, TextStyle> token) =>
    token.key != 'root' && token.value.color != null;

String? _lowContrast(
  String bubble,
  MapEntry<String, TextStyle> token,
  Color bg,
) {
  final color = token.value.color!;
  final ratio = _contrast(color, bg);
  if (ratio >= _minContrast) return null;
  return '$bubble bubble: ${token.key} '
      '${color.toARGB32().toRadixString(16)} '
      '= ${ratio.toStringAsFixed(2)}:1 (< 4.5)';
}

List<String> _lowContrastOnBubble(
  String bubble,
  Color bubbleColor,
  Color block,
  Map<String, TextStyle> tokens,
) {
  final bg = Color.alphaBlend(block, bubbleColor);
  return tokens.entries
      .where(_isCheckedToken)
      .map((token) => _lowContrast(bubble, token, bg))
      .whereType<String>()
      .toList();
}

/// Tokens under 4.5:1 on either bubble, once the block colour is blended on it.
List<String> _lowContrastTokens(ThemeData theme, Html html) {
  final scheme = theme.colorScheme;
  final bubbles = {
    'received': scheme.surfaceContainerLowest,
    'own': scheme.secondaryContainer,
  };
  return bubbles.entries
      .expand(
        (b) => _lowContrastOnBubble(
          b.key,
          b.value,
          html.codeBlockBackgroundColor!,
          html.codeBlockTheme!,
        ),
      )
      .toList();
}

Future<void> _expectEveryTokenReads(
  WidgetTester tester,
  Room room,
  Brightness brightness,
) async {
  final theme = await appThemeOf(tester, brightness);
  await _pump(tester, room, theme);
  final html = _htmlOf(tester);
  expect(html.codeBlockTheme, isNotNull, reason: 'no codeBlockTheme passed');
  expect(
    html.codeBlockBackgroundColor,
    isNotNull,
    reason: 'no codeBlockBackgroundColor passed',
  );
  final failures = _lowContrastTokens(theme, html);
  expect(failures, isEmpty, reason: failures.join('\n'));
}

void main() {
  late Room room;

  setUpAll(() async {
    final client = await getClient();
    room = Room(id: '!group:example.org', client: client);
  });

  group('HtmlMessage code block colours', () {
    testWidgets('in the light theme, code tokens use the brown-paper colours', (
      tester,
    ) async {
      await _pump(tester, room, ThemeData.light());

      expect(_htmlOf(tester).codeBlockTheme, brownPaperTheme);
    });

    testWidgets('in the dark theme, code tokens use the a11y-dark colours', (
      tester,
    ) async {
      await _pump(tester, room, ThemeData.dark());

      expect(_htmlOf(tester).codeBlockTheme, a11yDarkTheme);
    });

    testWidgets('in the dark theme, the code block is opaque #2C3039', (
      tester,
    ) async {
      await _pump(tester, room, ThemeData.dark());

      expect(
        _htmlOf(tester).codeBlockBackgroundColor,
        TwakeUiColors.dark.background.defaultColor,
      );
    });

    testWidgets(
      'in the light theme, the code block stays text.primary at 6 %',
      (tester) async {
        await _pump(tester, room, ThemeData.light());

        expect(
          _htmlOf(tester).codeBlockBackgroundColor,
          TwakeUiColors.light.text.primary.withValues(alpha: 0.06),
        );
      },
    );
  });

  group('code token contrast', () {
    testWidgets(
      'light: every token reads on both bubbles (4.5:1)',
      (tester) => _expectEveryTokenReads(tester, room, Brightness.light),
    );

    testWidgets(
      'dark: every token reads on both bubbles (4.5:1)',
      (tester) => _expectEveryTokenReads(tester, room, Brightness.dark),
    );
  });
}
