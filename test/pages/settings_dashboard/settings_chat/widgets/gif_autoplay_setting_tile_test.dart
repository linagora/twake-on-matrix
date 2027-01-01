import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:twake_chat/config/setting_keys.dart';
import 'package:twake_chat/data/gif_autoplay/datasources_impl/gif_autoplay_setting_source.provider.dart';
import 'package:twake_chat/di/global/get_it_initializer.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/settings_dashboard/settings_chat/widgets/gif_autoplay_setting_tile.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';

import '../../../../data/gif_autoplay/fake_gif_autoplay_setting_source.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    getIt.registerSingleton<ResponsiveUtils>(ResponsiveUtils());
  });

  tearDown(getIt.reset);

  Future<void> pumpTile(
    WidgetTester tester,
    FakeGifAutoplaySettingSource account,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          gifAutoplaySettingSourceProvider.overrideWithValue(account),
        ],
        child: const MaterialApp(
          localizationsDelegates: L10n.localizationsDelegates,
          supportedLocales: L10n.supportedLocales,
          home: Scaffold(body: GifAutoplaySettingTile()),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  SwitchListTile tile(WidgetTester tester) =>
      tester.widget(find.widgetWithText(SwitchListTile, 'GIF autoplay'));

  Future<void> toggle(WidgetTester tester) async {
    await tester.tap(find.byType(SwitchListTile));
    await tester.pumpAndSettle();
  }

  testWidgets('with no saved choice it shows the device value', (tester) async {
    SharedPreferences.setMockInitialValues({SettingKeys.gifAutoplay: false});

    await pumpTile(tester, FakeGifAutoplaySettingSource());

    expect(tile(tester).value, isFalse);
  });

  testWidgets('it follows a change made on another device', (tester) async {
    final account = FakeGifAutoplaySettingSource(true);
    await pumpTile(tester, account);
    expect(tile(tester).value, isTrue);

    account.saved.add(false);
    await tester.pumpAndSettle();

    expect(tile(tester).value, isFalse);
  });

  testWidgets('a toggle flips at once and saves for the account only', (
    tester,
  ) async {
    final account = FakeGifAutoplaySettingSource();
    await pumpTile(tester, account);

    await toggle(tester);

    expect(tile(tester).value, isFalse);
    expect(account.saves, [false]);
    final device = await SharedPreferences.getInstance();
    expect(device.getBool(SettingKeys.gifAutoplay), isNull);
  });

  testWidgets('it is locked while it saves', (tester) async {
    final account = FakeGifAutoplaySettingSource(true)..held = Completer();
    await pumpTile(tester, account);

    await toggle(tester);
    expect(tile(tester).onChanged, isNull);

    account.held!.complete();
    await tester.pumpAndSettle();
    expect(tile(tester).onChanged, isNotNull);
  });

  testWidgets('a failed save goes back and says so', (tester) async {
    final account = FakeGifAutoplaySettingSource(true)..fails = true;
    await pumpTile(tester, account);

    await toggle(tester);

    expect(tile(tester).value, isTrue);
    expect(tile(tester).onChanged, isNotNull);
    expect(find.text('Oops, something went wrong…'), findsOneWidget);
  });
}
