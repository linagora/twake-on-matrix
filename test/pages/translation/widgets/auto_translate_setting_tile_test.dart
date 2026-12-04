import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/data/translation/datasources_impl/auto_translate_setting_source.provider.dart';
import 'package:twake_chat/di/global/get_it_initializer.dart';
import 'package:twake_chat/domain/translation/entities/auto_translate_setting.dart';
import 'package:twake_chat/domain/translation/entities/translation_language.dart';
import 'package:twake_chat/domain/translation/exceptions/translation_exception.dart';
import 'package:twake_chat/domain/translation/sources/auto_translate_setting_source.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/translation/widgets/auto_translate_setting_tile.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';

const _switchKey = ValueKey('auto_translate_switch');
const _languageKey = ValueKey('auto_translate_language');

class _Source implements AutoTranslateSettingSource {
  final settings = StreamController<AutoTranslateSetting>.broadcast();
  final saves = <AutoTranslateSetting>[];
  bool fails = false;

  @override
  Stream<AutoTranslateSetting> watch() => settings.stream;

  @override
  Future<void> save(AutoTranslateSetting setting) async {
    if (fails) throw const AutoTranslateSaveFailed();
    saves.add(setting);
  }
}

void main() {
  late _Source source;

  setUp(() {
    source = _Source();
    getIt.registerSingleton<ResponsiveUtils>(ResponsiveUtils());
  });

  tearDown(() async {
    await source.settings.close();
    await getIt.reset();
  });

  Future<void> pumpTile(
    WidgetTester tester, {
    required AutoTranslateSetting setting,
    Locale locale = const Locale('en'),
  }) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          autoTranslateSettingSourceProvider.overrideWithValue(source),
        ],
        child: MaterialApp(
          locale: locale,
          localizationsDelegates: L10n.localizationsDelegates,
          supportedLocales: L10n.supportedLocales,
          home: const Scaffold(body: AutoTranslateSettingTile()),
        ),
      ),
    );
    source.settings.add(setting);
    await tester.pumpAndSettle();
  }

  testWidgets(
    'while off it shows the switch and what is sent, without the language row',
    (tester) async {
      await pumpTile(tester, setting: const AutoTranslateSetting.off());

      expect(find.byKey(_switchKey), findsOneWidget);
      expect(find.byKey(_languageKey), findsNothing);
      expect(
        find.text('Translate received messages automatically'),
        findsOneWidget,
      );
      expect(find.textContaining('goes to Scribe'), findsOneWidget);
    },
  );

  testWidgets('while on it shows the chosen language', (tester) async {
    await pumpTile(
      tester,
      setting: const AutoTranslateSetting(language: TranslationLanguage.french),
    );

    expect(find.byKey(_languageKey), findsOneWidget);
    expect(find.text('French'), findsOneWidget);
  });

  testWidgets('turning it on saves the language of the device', (tester) async {
    await pumpTile(
      tester,
      setting: const AutoTranslateSetting.off(),
      locale: const Locale('vi'),
    );

    await tester.tap(find.byKey(_switchKey));
    await tester.pumpAndSettle();

    expect(source.saves, [
      const AutoTranslateSetting(language: TranslationLanguage.vietnamese),
    ]);
  });

  testWidgets('the switch flips at once, before the sync echoes it', (
    tester,
  ) async {
    await pumpTile(tester, setting: const AutoTranslateSetting.off());

    await tester.tap(find.byKey(_switchKey));
    await tester.pumpAndSettle();

    final tile = tester.widget<SwitchListTile>(find.byKey(_switchKey));
    expect(tile.value, isTrue);
    expect(find.byKey(_languageKey), findsOneWidget);
  });

  testWidgets('the help says Translate in English quotes', (tester) async {
    await pumpTile(tester, setting: const AutoTranslateSetting.off());

    expect(find.textContaining('“Translate”'), findsOneWidget);
  });

  testWidgets('picking a language in the sheet saves it', (tester) async {
    await pumpTile(
      tester,
      setting: const AutoTranslateSetting(language: TranslationLanguage.french),
    );

    await tester.tap(find.byKey(_languageKey));
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(const ValueKey('translation_language_russian')),
    );
    await tester.pumpAndSettle();

    expect(source.saves, [
      const AutoTranslateSetting(language: TranslationLanguage.russian),
    ]);
  });

  testWidgets('a failed save shows a snackbar', (tester) async {
    source.fails = true;
    await pumpTile(tester, setting: const AutoTranslateSetting.off());

    await tester.tap(find.byKey(_switchKey));
    await tester.pumpAndSettle();

    expect(
      find.text("Couldn't change automatic translation. Try again."),
      findsOneWidget,
    );
  });
}
