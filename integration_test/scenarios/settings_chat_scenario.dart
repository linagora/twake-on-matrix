import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart' show Client;
import 'package:twake_chat/config/setting_keys.dart';
import 'package:twake_chat/data/gif_autoplay/models/gif_autoplay_content.dart';
import 'package:twake_chat/pages/settings_dashboard/settings/settings_view.dart';
import 'package:twake_chat/utils/famedlysdk_store.dart';
import 'package:twake_chat/widgets/matrix.dart' as twake;

import '../base/base_test_scenario.dart';
import '../help/soft_assertion_helper.dart';
import '../robots/home_robot.dart';
import '../robots/setting/settings_chat_robot.dart';

/// Mobile-only: toggle "GIF autoplay" in Settings > Chat and verify the new
/// value reaches the account data, leave the screen, open it again and verify
/// the switch still shows it, then toggle it back through the switch so the
/// account keeps its original value.
///
/// Drives the concrete settings robots directly.
class SettingsChatToggleScenario extends BaseTestScenario {
  SettingsChatToggleScenario(super.$, super.robots);

  Client get _client =>
      twake.Matrix.of($.tester.element(find.byType(Scaffold).first)).client;

  bool? get _savedChoice => const GifAutoplayContent().read(
    _client.accountData[GifAutoplayContent.type]?.content,
  );

  @override
  Future<void> runTestLogic() async {
    final s = SoftAssertHelper();
    final settingRobot = await HomeRobot($).gotoSettingScreen();
    final chatRobot = SettingsChatRobot($);

    await settingRobot.openChatSetting();
    await chatRobot.waitForView();
    final title = chatRobot.gifAutoplayTitle;
    await chatRobot.switchTile(title).waitUntilVisible();

    // The expectation comes from the account data and the device value it
    // falls back to, not from the tile under test.
    final initialValue =
        _savedChoice ?? await Store().getItemBool(SettingKeys.gifAutoplay);

    await chatRobot.toggleSwitch(title, from: initialValue);
    s.softAssertEquals(
      await _waitForSavedChoice(!initialValue),
      !initialValue,
      '"$title" was not saved for the account after the first toggle',
    );
    await chatRobot.backToSettingScreen();
    s.softAssertEquals(
      $(SettingsView).exists,
      true,
      'did not navigate back to Setting View',
    );

    await settingRobot.openChatSetting();
    await chatRobot.waitForView();
    await chatRobot.waitForSwitchValue(title, !initialValue);

    // Toggling back through the switch also leaves the account as it was.
    await chatRobot.toggleSwitch(title, from: !initialValue);
    s.softAssertEquals(
      await _waitForSavedChoice(initialValue),
      initialValue,
      '"$title" was not saved for the account after toggling back',
    );

    s.verifyAll();
  }

  /// The account data follows the switch only once the sync echoes the save.
  Future<bool?> _waitForSavedChoice(bool expected) async {
    final deadline = DateTime.now().add(const Duration(seconds: 30));
    while (_savedChoice != expected && DateTime.now().isBefore(deadline)) {
      await $.pump(const Duration(milliseconds: 500));
    }
    return _savedChoice;
  }
}
