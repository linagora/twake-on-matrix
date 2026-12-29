import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:linagora_design_flutter/twake_ui/twake_ui_colors.dart';
import 'package:twake_chat/widgets/highlight_text.dart';

void main() {
  Future<Color?> highlightColorIn(WidgetTester tester, ThemeData theme) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: theme,
        home: const HighlightText(
          text: 'hello world',
          searchWord: 'world',
          style: TextStyle(),
        ),
      ),
    );
    final text = tester.widget<Text>(find.byType(Text));
    final spans = (text.textSpan! as TextSpan).children!.cast<TextSpan>();
    return spans.firstWhere((span) => span.text == 'world').style?.color;
  }

  testWidgets('uses the dark warning token in dark theme', (tester) async {
    final color = await highlightColorIn(
      tester,
      ThemeData(brightness: Brightness.dark, extensions: [TwakeUiColors.dark]),
    );

    expect(color, TwakeUiColors.dark.warning.main);
  });

  testWidgets('keeps amber in light theme', (tester) async {
    final color = await highlightColorIn(tester, ThemeData.light());

    expect(color, Colors.amber[900]);
  });
}
