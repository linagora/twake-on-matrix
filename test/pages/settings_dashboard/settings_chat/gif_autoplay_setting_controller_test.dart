import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:twake_chat/data/gif_autoplay/datasources_impl/gif_autoplay_setting_source.provider.dart';
import 'package:twake_chat/domain/gif_autoplay/exceptions/gif_autoplay_exception.dart';
import 'package:twake_chat/pages/settings_dashboard/settings_chat/gif_autoplay_setting_controller.dart';

import '../../../data/gif_autoplay/fake_gif_autoplay_setting_source.dart';

void main() {
  late FakeGifAutoplaySettingSource account;
  late ProviderContainer container;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    account = FakeGifAutoplaySettingSource(true);
    container = ProviderContainer.test(
      retry: (_, _) => null,
      overrides: [gifAutoplaySettingSourceProvider.overrideWithValue(account)],
    );
    container.listen(gifAutoplaySettingControllerProvider, (_, _) {});
    await pumpEventQueue();
  });

  GifAutoplayWanted? wanted() =>
      container.read(gifAutoplaySettingControllerProvider);

  Future<void> save({required bool enabled}) => container
      .read(gifAutoplaySettingControllerProvider.notifier)
      .save(enabled: enabled);

  test('holds the wanted value until the account data echoes it', () async {
    account.held = Completer();
    final saving = save(enabled: false);
    expect(wanted(), (enabled: false, saving: true));

    account.held!.complete();
    await saving;
    expect(wanted(), (enabled: false, saving: false));

    account.saved.add(false);
    await pumpEventQueue();
    expect(wanted(), isNull);
  });

  test('a failed save forgets the wanted value and is rethrown', () async {
    account.fails = true;

    await expectLater(
      save(enabled: false),
      throwsA(isA<GifAutoplaySaveFailed>()),
    );

    expect(wanted(), isNull);
  });

  test('another account does not show the value wanted before', () async {
    await save(enabled: false);

    container.updateOverrides([
      gifAutoplaySettingSourceProvider.overrideWithValue(
        FakeGifAutoplaySettingSource(true),
      ),
    ]);
    await pumpEventQueue();

    expect(wanted(), isNull);
  });
}
