import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_localized_locales/flutter_localized_locales.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/config/localizations/localization_service.dart';
import 'package:twake_chat/data/local/localizations/language_cache_manager.dart';
import 'package:twake_chat/di/global/get_it_initializer.dart';
import 'package:twake_chat/domain/localizations/usecases/save_language_usecase.dart';
import 'package:twake_chat/domain/localizations/usecases/save_language_usecase.provider.dart';
import 'package:twake_chat/domain/repository/localizations/localizations_repository.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/settings_dashboard/settings_app_language/settings_app_language.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/domain/model/app_twake_information.dart';
import 'package:twake_chat/domain/model/common_settings_information.dart';
import 'package:twake_chat/domain/model/homeserver_summary.dart';
import 'package:twake_chat/domain/model/user_info/user_info.dart';
import 'package:twake_chat/domain/user_info/usecases/get_user_info_usecase.dart';
import 'package:twake_chat/domain/user_info/usecases/get_user_info_usecase.provider.dart';
import 'package:twake_chat/providers/active_matrix_client_provider.dart';
import 'package:twake_chat/providers/login_homeserver_summary_provider.dart';
import '../../../data/account/fakes.dart';
import '../../../domain/user_info/fake_user_info_repository.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';

class _FakeLocalizationsRepository implements LocalizationsRepository {
  final List<Locale> persisted = [];
  Completer<void>? gate;

  @override
  Future<void> persistLanguage(Locale locale) async {
    await gate?.future;
    persisted.add(locale);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _CountingUserInfoRepository extends FakeUserInfoRepository {
  int reads = 0;

  @override
  Future<UserInfo> getUserInfo(String userId, {bool refresh = false}) {
    reads++;
    return super.getUserInfo(userId, refresh: refresh);
  }
}

class _FakeLanguageCacheManager implements LanguageCacheManager {
  void Function()? onRead;

  @override
  Future<Locale?> getStoredLanguage() async {
    onRead?.call();
    return null;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late _FakeLocalizationsRepository repository;
  late _FakeLanguageCacheManager languages;
  late _CountingUserInfoRepository userInfo;

  setUp(() {
    repository = _FakeLocalizationsRepository();
    languages = _FakeLanguageCacheManager();
    userInfo = _CountingUserInfoRepository();
    getIt
      ..registerSingleton<LanguageCacheManager>(languages)
      ..registerSingleton(ResponsiveUtils());
    LocalizationService.currentLocale.value = LocalizationService.defaultLocale;
  });

  tearDown(() async {
    await getIt.reset();
    LocalizationService.sharedLocale.value = null;
    LocalizationService.currentLocale.value = LocalizationService.defaultLocale;
  });

  Future<void> pumpScreen(
    WidgetTester tester, {
    CommonSettingsInformation? commonSettings,
  }) => tester.pumpWidget(
    ProviderScope(
      overrides: [
        activeMatrixClientProvider.overrideWithValue(
          FakeAccountClient('alice', userID: '@alice:example.com'),
        ),
        loginHomeserverSummaryProvider.overrideWithBuild(
          (_, _) => HomeserverSummary(
            discoveryInformation: DiscoveryInformation(
              mHomeserver: HomeserverInformation(
                baseUrl: Uri.parse('https://matrix.example.com'),
              ),
              additionalProperties: {
                if (commonSettings != null)
                  AppTwakeInformation.appTwakeInformationKey: {
                    'common_settings': commonSettings.toJson(),
                  },
              },
            ),
            versions: GetVersionsResponse(versions: []),
            loginFlows: [],
          ),
        ),
        getUserInfoUseCaseProvider.overrideWithValue(
          GetUserInfoUseCase(userInfo),
        ),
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

  group('with a language in the Common Settings', () {
    testWidgets('says it is set there', (tester) async {
      LocalizationService.sharedLocale.value = const Locale('en');
      await pumpScreen(tester);
      await tester.pumpAndSettle();

      expect(
        find.text(
          'Your language is set in the Common Settings and changes there.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('links to them', (tester) async {
      LocalizationService.sharedLocale.value = const Locale('en');
      await pumpScreen(
        tester,
        commonSettings: const CommonSettingsInformation(
          enabled: true,
          applicationUrl: 'https://settings.example.com/{username}',
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Open Common Settings'), findsOneWidget);
    });

    testWidgets('does not link to them when they are disabled', (tester) async {
      LocalizationService.sharedLocale.value = const Locale('en');
      await pumpScreen(
        tester,
        commonSettings: const CommonSettingsInformation(
          enabled: false,
          applicationUrl: 'https://settings.example.com/{username}',
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Open Common Settings'), findsNothing);
    });

    testWidgets('keeps the language when another one is tapped', (
      tester,
    ) async {
      LocalizationService.sharedLocale.value = const Locale('en');
      await pumpScreen(tester);
      await tester.pumpAndSettle();

      await tester.tap(find.text('French'));
      await tester.pumpAndSettle();

      expect(LocalizationService.currentLocale.value.languageCode, 'en');
      expect(repository.persisted, isEmpty);
    });
  });

  testWidgets('without one, the user info is not read', (tester) async {
    await pumpScreen(
      tester,
      commonSettings: const CommonSettingsInformation(
        enabled: true,
        applicationUrl: 'https://settings.example.com/{username}',
      ),
    );
    await tester.pumpAndSettle();

    expect(userInfo.reads, 0);
  });

  testWidgets('without one, a tapped language is saved', (tester) async {
    await pumpScreen(tester);
    await tester.pumpAndSettle();

    expect(
      find.text(
        'Your language is set in the Common Settings and changes there.',
      ),
      findsNothing,
    );
    await tester.runAsync(() async {
      await tester.tap(find.text('French'));
      await Future<void>.delayed(Duration.zero);
    });

    expect(LocalizationService.currentLocale.value.languageCode, 'fr');
    expect(repository.persisted, [const Locale('fr')]);
  });

  testWidgets('a language of the Common Settings that arrives during the save '
      'wins', (tester) async {
    await pumpScreen(tester);
    await tester.pumpAndSettle();
    repository.gate = Completer<void>();
    final controller = tester.state<SettingsAppLanguageController>(
      find.byType(SettingsAppLanguage),
    );

    await tester.runAsync(() async {
      final saving = controller.changeLanguage(const Locale('fr'));
      LocalizationService.sharedLocale.value = const Locale('en');
      LocalizationService.currentLocale.value = const Locale('en');
      repository.gate!.complete();
      await saving;
    });

    expect(LocalizationService.currentLocale.value.languageCode, 'en');
  });

  testWidgets('the saved language never overwrites a language of the Common '
      'Settings that arrives while it is applied', (tester) async {
    await pumpScreen(tester);
    await tester.pumpAndSettle();
    languages.onRead = () {
      LocalizationService.sharedLocale.value = const Locale('en');
      LocalizationService.currentLocale.value = const Locale('en');
    };
    final controller = tester.state<SettingsAppLanguageController>(
      find.byType(SettingsAppLanguage),
    );

    await tester.runAsync(() => controller.changeLanguage(const Locale('fr')));

    expect(
      LocalizationService.currentLocale.value,
      LocalizationService.sharedLocale.value ?? const Locale('fr'),
    );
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
