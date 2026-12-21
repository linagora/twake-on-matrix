import 'package:flutter/material.dart';
import 'package:flutter_localized_locales/flutter_localized_locales.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/config/localizations/localization_service.dart';
import 'package:twake_chat/di/global/get_it_initializer.dart';
import 'package:twake_chat/domain/localizations/usecases/save_language_usecase.dart';
import 'package:twake_chat/domain/localizations/usecases/save_language_usecase.provider.dart';
import 'package:twake_chat/domain/repository/localizations/localizations_repository.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/settings_dashboard/settings_app_language/settings_app_language.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';

class _FakeLocalizationsRepository extends Fake
    implements LocalizationsRepository {
  final persisted = <Locale>[];

  @override
  Future<void> persistLanguage(Locale locale) async => persisted.add(locale);
}

void main() {
  setUp(() => getIt.registerSingleton(ResponsiveUtils()));

  tearDown(() async {
    await getIt.reset();
    LocalizationService.currentLocale.value = LocalizationService.defaultLocale;
  });

  testWidgets('a tapped language is saved and applied', (tester) async {
    final repository = _FakeLocalizationsRepository();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          saveLanguageUseCaseProvider.overrideWithValue(
            SaveLanguageUseCase(repository),
          ),
        ],
        child: const MaterialApp(
          localizationsDelegates: [
            LocaleNamesLocalizationsDelegate(),
            ...L10n.localizationsDelegates,
          ],
          supportedLocales: L10n.supportedLocales,
          home: SettingsAppLanguage(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.runAsync(() async {
      await tester.tap(find.text('French'));
      await Future<void>.delayed(Duration.zero);
    });

    expect(LocalizationService.currentLocale.value.languageCode, 'fr');
    expect(repository.persisted, [const Locale('fr')]);
  });

  group('supportedLocaleOf', () {
    test('reads a region-tagged language', () {
      expect(
        LocalizationService.supportedLocaleOf('fr-FR'),
        const Locale('fr'),
      );
      expect(
        LocalizationService.supportedLocaleOf('vi_VN'),
        const Locale('vi'),
      );
    });

    test('is null for a language the app lacks, or none', () {
      expect(LocalizationService.supportedLocaleOf('de'), isNull);
      expect(LocalizationService.supportedLocaleOf(null), isNull);
    });
  });
}
