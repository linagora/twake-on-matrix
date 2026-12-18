import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:twake_chat/config/app_config.dart';
import 'package:twake_chat/config/chat_display_settings.dart';
import 'package:twake_chat/config/setting_keys.dart';
import 'package:twake_chat/utils/famedlysdk_store.dart';

void main() {
  late Map<String, bool> saved;

  setUp(() {
    saved = {
      'renderHtml': AppConfig.renderHtml,
      'hideUnknownEvents': AppConfig.hideUnknownEvents,
      'hideUnimportantStateEvents': AppConfig.hideUnimportantStateEvents,
      'autoplayImages': AppConfig.autoplayImages,
      'gifAutoplay': AppConfig.gifAutoplay,
    };
  });

  tearDown(() {
    AppConfig.renderHtml = saved['renderHtml']!;
    AppConfig.hideUnknownEvents = saved['hideUnknownEvents']!;
    AppConfig.hideUnimportantStateEvents = saved['hideUnimportantStateEvents']!;
    AppConfig.autoplayImages = saved['autoplayImages']!;
    AppConfig.gifAutoplay = saved['gifAutoplay']!;
  });

  test(
    'load restores every switch of Settings > Chat from the store',
    () async {
      SharedPreferences.setMockInitialValues({
        SettingKeys.renderHtml: false,
        SettingKeys.hideUnknownEvents: false,
        SettingKeys.hideUnimportantStateEvents: false,
        SettingKeys.autoplayImages: false,
        SettingKeys.gifAutoplay: false,
      });

      await ChatDisplaySettings.load(Store());

      expect(AppConfig.renderHtml, isFalse);
      expect(AppConfig.hideUnknownEvents, isFalse);
      expect(AppConfig.hideUnimportantStateEvents, isFalse);
      expect(AppConfig.autoplayImages, isFalse);
      expect(AppConfig.gifAutoplay, isFalse);
    },
  );

  test('load keeps the defaults when nothing is stored', () async {
    SharedPreferences.setMockInitialValues({});

    await ChatDisplaySettings.load(Store());

    expect(AppConfig.hideUnimportantStateEvents, isTrue);
    expect(AppConfig.renderHtml, isTrue);
  });
}
