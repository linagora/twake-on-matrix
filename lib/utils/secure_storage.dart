import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/config/setting_keys.dart';

const secureStorage = FlutterSecureStorage(
  mOptions: MacOsOptions(useDataProtectionKeyChain: false),
);

Future<bool> hasAppPin() async {
  try {
    final pin = await secureStorage.read(key: SettingKeys.appLockKey);
    return pin?.isNotEmpty ?? false;
  } catch (e, s) {
    Logs().e('Unable to read the PIN', e, s);
    return true;
  }
}
