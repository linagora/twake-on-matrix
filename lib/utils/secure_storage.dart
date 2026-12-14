import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/config/setting_keys.dart';

const secureStorage = FlutterSecureStorage(
  mOptions: MacOsOptions(useDataProtectionKeyChain: false),
);

/// Whether the app is locked by a PIN. A PIN that cannot be read counts as
/// set: the caller is about to act without the unlock.
Future<bool> hasAppPin() async {
  try {
    final pin = await secureStorage.read(key: SettingKeys.appLockKey);
    return pin?.isNotEmpty ?? false;
  } catch (e, s) {
    Logs().e('Unable to read the PIN', e, s);
    return true;
  }
}
