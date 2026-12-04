import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:matrix/matrix.dart' show Logs;
import 'package:twake_chat/utils/platform_infos.dart';

/// The Android activity over the lock screen while a call rings, and only
/// then: under it are the chats.
abstract final class AndroidCallScreen {
  static const _channel = MethodChannel('app.twake.android.chat/call_screen');

  static var _ringScreens = 0;

  @visibleForTesting
  static var canShowOverLock = PlatformInfos.isAndroid;

  /// Never throws: without an activity, the ring still shows, under the lock.
  static Future<void> showWhenLocked({required bool isShown}) async {
    try {
      await _channel.invokeMethod<void>('showWhenLocked', isShown);
    } catch (error, stackTrace) {
      Logs().w('[Call] Not shown over the lock screen', error, stackTrace);
    }
  }

  /// Shown over the lock screen until the last ring screen held is released.
  static Future<void> holdOverLock() async {
    if (!canShowOverLock) return;
    _ringScreens++;
    await showWhenLocked(isShown: true);
  }

  static Future<void> releaseOverLock() async {
    if (_ringScreens == 0) return;
    _ringScreens--;
    if (_ringScreens == 0) await showWhenLocked(isShown: false);
  }

  /// Asks to unlock the phone; false when the user does not.
  static Future<bool> unlock() async =>
      await _channel.invokeMethod<bool>('unlock') ?? false;

  /// Android 14 grants full-screen calls only to the apps the user allows.
  static Future<bool> canUseFullScreenIntent() async =>
      await _channel.invokeMethod<bool>('canUseFullScreenIntent') ?? true;
}
