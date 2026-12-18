import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/config/localizations/localization_service.dart';
import 'package:twake_chat/domain/localizations/usecases/save_language_usecase.provider.dart';
import 'package:twake_chat/pages/settings_dashboard/common_settings_link.dart';
import 'package:twake_chat/pages/settings_dashboard/settings_app_language/settings_app_language_view.dart';

class SettingsAppLanguage extends ConsumerStatefulWidget {
  const SettingsAppLanguage({super.key});

  @override
  ConsumerState<SettingsAppLanguage> createState() =>
      SettingsAppLanguageController();
}

class SettingsAppLanguageController extends ConsumerState<SettingsAppLanguage> {
  List<Locale> get supportedLocales {
    final List<Locale> copySupportedLocales = List.from(
      LocalizationService.supportedLocales,
    );

    copySupportedLocales.sort(
      (a, b) => a.languageCode.compareTo(b.languageCode),
    );

    return copySupportedLocales;
  }

  // TODO: [transitional] The current locale is still owned by LocalizationService.
  ValueNotifier<Locale> get currentLocale => LocalizationService.currentLocale;

  // TODO: [transitional] TW-4067 Owned by LocalizationService, like currentLocale.
  ValueNotifier<Locale?> get sharedLocale => LocalizationService.sharedLocale;

  void openCommonSettings(String url) => openCommonSettingsLink(context, url);

  Future<void> changeLanguage(Locale selectedLocale) async {
    if (sharedLocale.value != null) return;
    currentLocale.value = selectedLocale;
    try {
      await ref.read(saveLanguageUseCaseProvider).execute(selectedLocale);
    } catch (e, s) {
      Logs().e('SettingsAppLanguageController::changeLanguage()', e, s);
      return;
    }
    if (!mounted || sharedLocale.value != null) return;
    LocalizationService.applyLocale(selectedLocale);
  }

  @override
  Widget build(BuildContext context) =>
      SettingsAppLanguageView(controller: this);
}
