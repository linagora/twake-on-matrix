import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/config/setting_keys.dart';
import 'package:twake_chat/utils/secure_storage.dart';

import 'fake_keychain.dart';

/// Need (PR #4072): a share to a picked chat is sent without unlocking only
/// when no app PIN guards the app. A PIN that cannot be read counts as set.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakeKeychain keychain;

  setUp(() {
    keychain = FakeKeychain()..install();
  });

  test('no PIN stored: the app is not locked', () async {
    expect(await hasAppPin(), isFalse);
  });

  test('a PIN stored: the app is locked', () async {
    keychain[SettingKeys.appLockKey] = '1234';

    expect(await hasAppPin(), isTrue);
  });

  test('a PIN the keychain cannot read counts as set', () async {
    keychain[SettingKeys.appLockKey] = '1234';
    keychain.failReads = true;

    expect(await hasAppPin(), isTrue);
  });

  test(
    'a keychain that cannot be read without any PIN counts as set',
    () async {
      keychain.failReads = true;

      expect(await hasAppPin(), isTrue);
    },
  );
}
