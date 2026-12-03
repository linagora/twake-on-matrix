import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/domain/translation/entities/translation_language.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/translation/widgets/translation_language_sheet.dart';

void main() {
  late Future<TranslationLanguage?> picked;

  Future<void> openSheet(
    WidgetTester tester, {
    String? encryptionNotice,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: L10n.localizationsDelegates,
        supportedLocales: L10n.supportedLocales,
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => picked = TranslationLanguageSheet.show(
                context,
                encryptionNotice: encryptionNotice,
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  testWidgets('lists the four languages in order under its title', (
    tester,
  ) async {
    await openSheet(tester);

    expect(find.text('Translate into'), findsOneWidget);
    final tops = [
      for (final label in ['French', 'English', 'Russian', 'Vietnamese'])
        tester.getTopLeft(find.text(label)).dy,
    ];
    expect(tops, [...tops]..sort());
    for (final language in TranslationLanguage.values) {
      expect(
        find.byKey(ValueKey('translation_language_${language.name}')),
        findsOneWidget,
      );
    }
  });

  testWidgets('a tap on a language picks it', (tester) async {
    await openSheet(tester);

    await tester.tap(find.text('Russian'));
    await tester.pumpAndSettle();

    expect(await picked, TranslationLanguage.russian);
    expect(find.text('Translate into'), findsNothing);
  });

  testWidgets('dismissing picks nothing', (tester) async {
    await openSheet(tester);

    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();

    expect(await picked, isNull);
  });

  testWidgets('shows the encryption notice it is given', (tester) async {
    await openSheet(tester, encryptionNotice: 'Sent outside the encryption');

    expect(find.text('Sent outside the encryption'), findsOneWidget);
  });

  testWidgets('shows no notice without one', (tester) async {
    await openSheet(tester);

    expect(find.textContaining('outside the encryption'), findsNothing);
  });

  testWidgets('the last language stays reachable on a short screen', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(800, 390);
    addTearDown(tester.view.reset);
    await openSheet(tester);

    await tester.scrollUntilVisible(
      find.text('Vietnamese'),
      40,
      scrollable: find.descendant(
        of: find.byType(TranslationLanguageSheet),
        matching: find.byType(Scrollable),
      ),
      maxScrolls: 20,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Vietnamese'));
    await tester.pumpAndSettle();

    expect(await picked, TranslationLanguage.vietnamese);
  });
}
