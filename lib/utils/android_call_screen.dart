import 'package:flutter/services.dart';

/// The Android activity over the lock screen while a call rings, and only
/// then: under it are the chats.
abstract final class AndroidCallScreen {
  static const _channel = MethodChannel('app.twake.android.chat/call_screen');

  static Future<void> showWhenLocked({required bool isShown}) =>
      _channel.invokeMethod<void>('showWhenLocked', isShown);

  /// Asks to unlock the phone; false when the user does not.
  static Future<bool> unlock() async =>
      await _channel.invokeMethod<bool>('unlock') ?? false;

  /// Android 14 grants full-screen calls only to the apps the user allows.
  static Future<bool> canUseFullScreenIntent() async =>
      await _channel.invokeMethod<bool>('canUseFullScreenIntent') ?? true;
}
