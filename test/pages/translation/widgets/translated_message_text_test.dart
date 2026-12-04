import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/translation/widgets/translated_message_text.dart';

void main() {
  late int showOriginalTaps;

  setUp(() => showOriginalTaps = 0);

  Future<void> pumpText(WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: L10n.localizationsDelegates,
        supportedLocales: L10n.supportedLocales,
        home: Scaffold(
          body: TranslatedMessageText(
            text: 'Hello',
            onShowOriginal: () => showOriginalTaps++,
            timestamp: const Text('10:42'),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('shows the translation in italics', (tester) async {
    await pumpText(tester);

    final text = tester.widget<Text>(
      find.byKey(const ValueKey('translated_message_text')),
    );
    expect(text.data, 'Hello');
    expect(text.style?.fontStyle, FontStyle.italic);
  });

  testWidgets(
    'says the Scribe translated it and keeps room for the time the bubble draws',
    (tester) async {
      await pumpText(tester);

      expect(find.text('Translated by Scribe'), findsOneWidget);
      expect(find.text('10:42'), findsOneWidget);
      expect(find.text('10:42').hitTestable(), findsNothing);
      expect(tester.getSize(find.text('10:42')).height, greaterThan(0));
    },
  );

  testWidgets('show original calls back once', (tester) async {
    await pumpText(tester);

    await tester.tap(find.byKey(const ValueKey('show_original_message')));
    await tester.pump();

    expect(find.text('Show original'), findsOneWidget);
    expect(showOriginalTaps, 1);
  });
}
