import 'package:twake_chat/pages/device_settings/device_settings.dart';
import 'package:twake_chat/pages/settings_dashboard/settings_app_language/settings_app_language.dart';
import 'package:twake_chat/pages/settings_dashboard/settings_chat/settings_chat_view.dart';
import 'package:twake_chat/pages/settings_dashboard/settings_notifications/settings_notifications_view.dart';
import 'package:twake_chat/pages/settings_dashboard/settings_security/settings_security_view.dart';
import 'package:twake_chat/presentation/enum/settings/settings_enum.dart';
import 'package:twake_chat/presentation/widget_keys/settings_keys.dart';
import 'package:flutter/material.dart';
import 'package:linagora_design_flutter/dialog/confirmation_dialog_builder.dart';
import 'package:patrol/patrol.dart';

import '../abstract/abstract_setting_robot.dart';
import '../home_robot.dart';

class SettingRobot extends HomeRobot implements AbstractSettingRobot {
  SettingRobot(super.$);

  PatrolFinder title() {
    return $(AppBar).$(Text);
  }

  PatrolFinder chatSetting() {
    return $("Chat");
  }

  PatrolFinder privacyAndSecuritySetting() {
    return $(Key(SettingEnum.privacyAndSecurity.name));
  }

  PatrolFinder notificationsSetting() {
    return $("Notifications");
  }

  PatrolFinder appLanguageSetting() {
    return $("App Language");
  }

  PatrolFinder deviceSetting() {
    return $(Key(SettingEnum.devices.name));
  }

  PatrolFinder helpSetting() {
    return $("Help");
  }

  PatrolFinder about() {
    return $("About");
  }

  PatrolFinder logout() {
    return $("Sign out");
  }

  @override
  Future<void> openChatSetting() async {
    await chatSetting().tap();
    await $.waitUntilVisible($(SettingsChatView));
  }

  @override
  Future<void> openPrivacyAndSecuritySetting() async {
    await privacyAndSecuritySetting().tap();
    await $.waitUntilVisible($(SettingsSecurityView));
  }

  @override
  Future<void> openNotificationSetting() async {
    await notificationsSetting().tap();
    await $.waitUntilVisible($(SettingsNotificationsView));
  }

  @override
  Future<void> openAppLanguageSetting() async {
    await appLanguageSetting().tap();
    await $.waitUntilVisible($(SettingsAppLanguage));
  }

  @override
  Future<void> openDevicesSetting() async {
    await $.scrollUntilVisible(
      finder: deviceSetting(),
      view: $(SettingsKeys.listViewContent.key).$(Scrollable),
    );
    await deviceSetting().tap();
    await $.waitUntilVisible($(DevicesSettings));
  }

  @override
  Future<void> viewAboutInfo() async {
    await about().tap();
    await $.waitUntilVisible($(Text).containing('Version:'));
  }

  @override
  Future<void> logoutOfApp() async {
    // Logout is below the fold on a phone, and `tap` does not scroll.
    await $.scrollUntilVisible(
      finder: logout(),
      view: $(SettingsKeys.listViewContent.key).$(Scrollable),
    );
    await logout().tap();
    await $.waitUntilVisible($(ConfirmationDialogBuilder));
  }
}
