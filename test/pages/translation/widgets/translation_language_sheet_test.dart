import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/domain/translation/entities/translation_language.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/translation/widgets/translation_language_sheet.dart';

class _Sheet {
  _Sheet(this.tester);

  final WidgetTester tester;
  late Future<TranslationLanguage?> picked;

  Future<void> open({String? encryptionNotice}) async {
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

  Future<void> tapLanguage(String label) async {
    await tester.tap(find.text(label));
    await tester.pumpAndSettle();
  }
}

abstract final class _Scenarios {
  static Future<void> listsLanguagesInOrder(WidgetTester tester) async {
    await _Sheet(tester).open();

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
  }

  static Future<void> tapPicksLanguage(WidgetTester tester) async {
    final sheet = _Sheet(tester);
    await sheet.open();

    await sheet.tapLanguage('Russian');

    expect(await sheet.picked, TranslationLanguage.russian);
    expect(find.text('Translate into'), findsNothing);
  }

  static Future<void> dismissPicksNothing(WidgetTester tester) async {
    final sheet = _Sheet(tester);
    await sheet.open();

    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();

    expect(await sheet.picked, isNull);
  }

  static Future<void> showsGivenNotice(WidgetTester tester) async {
    await _Sheet(tester).open(encryptionNotice: 'Sent outside the encryption');

    expect(find.text('Sent outside the encryption'), findsOneWidget);
  }

  static Future<void> showsNoNoticeWithoutOne(WidgetTester tester) async {
    await _Sheet(tester).open();

    expect(find.textContaining('outside the encryption'), findsNothing);
  }

  static Future<void> lastLanguageReachableOnShortScreen(
    WidgetTester tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(800, 390);
    addTearDown(tester.view.reset);
    final sheet = _Sheet(tester);
    await sheet.open();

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
    await sheet.tapLanguage('Vietnamese');

    expect(await sheet.picked, TranslationLanguage.vietnamese);
  }
}

void main() {
  testWidgets(
    'lists the four languages in order under its title',
    _Scenarios.listsLanguagesInOrder,
  );
  testWidgets('a tap on a language picks it', _Scenarios.tapPicksLanguage);
  testWidgets('dismissing picks nothing', _Scenarios.dismissPicksNothing);
  testWidgets(
    'shows the encryption notice it is given',
    _Scenarios.showsGivenNotice,
  );
  testWidgets(
    'shows no notice without one',
    _Scenarios.showsNoNoticeWithoutOne,
  );
  testWidgets(
    'the last language stays reachable on a short screen',
    _Scenarios.lastLanguageReachableOnShortScreen,
  );
}
