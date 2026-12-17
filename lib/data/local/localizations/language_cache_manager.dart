import 'dart:ui';
import 'package:twake_chat/utils/famedlysdk_store.dart';
import 'package:matrix/matrix.dart';

class LanguageCacheManager {
  static const keyLanguageCode = 'LANGUAGE_CODE';
  static const keyCountryCode = 'COUNTRY_CODE';
  static const keySharedLanguagePrefix = 'SHARED_LANGUAGE_';

  LanguageCacheManager(this.pres);

  final Store pres;

  Future<void> persistLanguage(Locale localeCurrent) async {
    await Future.wait([
      pres.setItem(keyLanguageCode, localeCurrent.languageCode),
      pres.setItem(keyCountryCode, localeCurrent.countryCode ?? ''),
    ]);
  }

  Future<Locale?> getStoredLanguage() async {
    String? languageCode;
    String? countryCode;

    languageCode = await pres.getItem(keyLanguageCode);
    countryCode = await pres.getItem(keyCountryCode);
    Logs().d(
      'LanguageCacheManager::getStoredLanguage(): languageCode: $languageCode',
    );
    if (languageCode?.isNotEmpty == true) {
      return Locale(languageCode!, countryCode);
    }
    return null;
  }

  Future<void> persistSharedLanguage(String userId, String? language) =>
      language == null
      ? pres.deleteItem('$keySharedLanguagePrefix$userId')
      : pres.setItem('$keySharedLanguagePrefix$userId', language);

  Future<String?> getSharedLanguage(String userId) =>
      pres.getItem('$keySharedLanguagePrefix$userId');

  Future<void> removeLanguage() async {
    return Future.sync(() async {
      await Future.wait([
        pres.deleteItem(keyLanguageCode),
        pres.deleteItem(keyCountryCode),
      ]);
    }).catchError((error) {
      Logs().e('LanguageCacheManager::removeLanguage(): error: $error');
      return null;
    });
  }
}
