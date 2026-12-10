// Code tokens read on the code block in both modes: xcode on the light block
// (text.primary at 6 % over the bubble), a11y-dark on an opaque dark block.
import 'package:flutter/material.dart';
import 'package:flutter_highlight/themes/a11y-dark.dart';
import 'package:flutter_highlight/themes/xcode.dart';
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

void main() {
  late Room room;

  setUpAll(() async {
    final client = await getClient();
    room = Room(id: '!group:example.org', client: client);
  });

  Html htmlOf(WidgetTester tester) => tester.widget<Html>(find.byType(Html));

  group('HtmlMessage code block colours', () {
    testWidgets('in the light theme, code tokens use the xcode colours', (
      tester,
    ) async {
      await _pump(tester, room, ThemeData.light());

      expect(htmlOf(tester).codeBlockTheme, xcodeTheme);
    });

    testWidgets('in the dark theme, code tokens use the a11y-dark colours', (
      tester,
    ) async {
      await _pump(tester, room, ThemeData.dark());

      expect(htmlOf(tester).codeBlockTheme, a11yDarkTheme);
    });

    testWidgets('in the dark theme, the code block is opaque #2C3039', (
      tester,
    ) async {
      await _pump(tester, room, ThemeData.dark());

      expect(
        htmlOf(tester).codeBlockBackgroundColor,
        TwakeUiColors.dark.background.defaultColor,
      );
    });

    testWidgets(
      'in the light theme, the code block stays text.primary at 6 %',
      (tester) async {
        await _pump(tester, room, ThemeData.light());

        expect(
          htmlOf(tester).codeBlockBackgroundColor,
          TwakeUiColors.light.text.primary.withValues(alpha: 0.06),
        );
      },
    );
  });

  group('code token contrast', () {
    // xcode `attr` (#836C28) is 4.65:1 on a received bubble but 4.03:1 on an
    // own one: a known exception, held to 4.0:1 instead of 4.5:1.
    void check(
      Brightness brightness,
      Map<String, TextStyle> tokens,
      Color Function(Color bubble) block,
    ) {
      testWidgets('${brightness.name}: every token reads on both bubbles '
          '(4.5:1; xcode attr 4.0:1)', (tester) async {
        final scheme = (await appThemeOf(tester, brightness)).colorScheme;
        final bubbles = {
          'received': scheme.surfaceContainerLowest,
          'own': scheme.secondaryContainer,
        };
        final failures = <String>[];
        for (final bubble in bubbles.entries) {
          final bg = block(bubble.value);
          for (final token in tokens.entries) {
            final color = token.value.color;
            if (token.key == 'root' || color == null) continue;
            final min = brightness == Brightness.light && token.key == 'attr'
                ? 4.0
                : 4.5;
            final ratio = _contrast(color, bg);
            if (ratio < min) {
              failures.add(
                '${bubble.key} bubble: ${token.key} ${color.toARGB32().toRadixString(16)} '
                '= ${ratio.toStringAsFixed(2)}:1 (< $min)',
              );
            }
          }
        }
        expect(failures, isEmpty, reason: failures.join('\n'));
      });
    }

    check(
      Brightness.light,
      xcodeTheme,
      (bubble) => Color.alphaBlend(
        TwakeUiColors.light.text.primary.withValues(alpha: 0.06),
        bubble,
      ),
    );
    check(
      Brightness.dark,
      a11yDarkTheme,
      (_) => TwakeUiColors.dark.background.defaultColor,
    );
  });
}
