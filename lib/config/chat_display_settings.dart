import 'package:twake_chat/config/app_config.dart';
import 'package:twake_chat/config/setting_keys.dart';
import 'package:twake_chat/utils/famedlysdk_store.dart';

typedef _Flag = ({String key, bool Function() read, void Function(bool) write});

abstract final class ChatDisplaySettings {
  static final List<_Flag> _flags = [
    (
      key: SettingKeys.renderHtml,
      read: () => AppConfig.renderHtml,
      write: (value) => AppConfig.renderHtml = value,
    ),
    (
      key: SettingKeys.hideUnknownEvents,
      read: () => AppConfig.hideUnknownEvents,
      write: (value) => AppConfig.hideUnknownEvents = value,
    ),
    (
      key: SettingKeys.hideUnimportantStateEvents,
      read: () => AppConfig.hideUnimportantStateEvents,
      write: (value) => AppConfig.hideUnimportantStateEvents = value,
    ),
    (
      key: SettingKeys.autoplayImages,
      read: () => AppConfig.autoplayImages,
      write: (value) => AppConfig.autoplayImages = value,
    ),
    (
      key: SettingKeys.gifAutoplay,
      read: () => AppConfig.gifAutoplay,
      write: (value) => AppConfig.gifAutoplay = value,
    ),
  ];

  static Future<void> load(Store store) => Future.wait([
    for (final flag in _flags)
      store.getItemBool(flag.key, flag.read()).then(flag.write),
  ]);
}
