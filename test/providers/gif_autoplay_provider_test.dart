import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:twake_chat/config/setting_keys.dart';
import 'package:twake_chat/data/gif_autoplay/datasources_impl/gif_autoplay_setting_source.provider.dart';
import 'package:twake_chat/providers/gif_autoplay_provider.dart';

import '../data/gif_autoplay/fake_gif_autoplay_setting_source.dart';

void main() {
  Future<ProviderContainer> containerFor(
    FakeGifAutoplaySettingSource account, {
    bool? deviceValue,
  }) async {
    SharedPreferences.setMockInitialValues({
      SettingKeys.gifAutoplay: ?deviceValue,
    });
    final container = ProviderContainer.test(
      retry: (_, _) => null,
      overrides: [gifAutoplaySettingSourceProvider.overrideWithValue(account)],
    );
    container.listen(gifAutoplayProvider, (_, _) {});
    await pumpEventQueue();
    return container;
  }

  for (final (saved, deviceValue, expected) in [
    (null, null, true),
    (null, false, false),
    (true, false, true),
    (false, true, false),
  ]) {
    test('account_${saved}_device_${deviceValue}_is_$expected', () async {
      final account = FakeGifAutoplaySettingSource(saved);
      final container = await containerFor(account, deviceValue: deviceValue);

      expect(container.read(gifAutoplayProvider).value, expected);
      expect(account.saves, isEmpty);
    });
  }

  test('aChoiceFromAnotherDevice_showsLive', () async {
    final account = FakeGifAutoplaySettingSource();
    final container = await containerFor(account);

    account.saved.add(false);
    await pumpEventQueue();

    expect(container.read(gifAutoplayProvider).value, isFalse);
  });

  test('afterAnAccountSwitch_theNewAccountDecides', () async {
    final container = await containerFor(FakeGifAutoplaySettingSource(false));

    container.updateOverrides([
      gifAutoplaySettingSourceProvider.overrideWithValue(
        FakeGifAutoplaySettingSource(),
      ),
    ]);
    await pumpEventQueue();

    expect(container.read(gifAutoplayProvider).value, isTrue);
  });
}
