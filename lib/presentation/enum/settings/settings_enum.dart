import 'package:flutter/material.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';

enum SettingEnum {
  profile,
  chatSettings,
  personalization,
  privacyAndSecurity,
  notificationAndSounds,
  chatFolders,
  archive,
  appLanguage,
  devices,
  dataAndStorage,
  help,
  about,
  deleteAccount,
  logout;

  String titleSettings(BuildContext context) {
    switch (this) {
      case SettingEnum.chatSettings:
        return L10n.of(context)!.chat;
      case SettingEnum.personalization:
        return L10n.of(context)!.personalization;
      case SettingEnum.privacyAndSecurity:
        return L10n.of(context)!.privacyAndSecurity;
      case SettingEnum.notificationAndSounds:
        return L10n.of(context)!.notifications;
      case SettingEnum.chatFolders:
        return L10n.of(context)!.chatFolders;
      case SettingEnum.archive:
        return L10n.of(context)!.archive;
      case SettingEnum.appLanguage:
        return L10n.of(context)!.appLanguage;
      case SettingEnum.devices:
        return L10n.of(context)!.devices;
      case SettingEnum.help:
        return L10n.of(context)!.help;
      case SettingEnum.about:
        return L10n.of(context)!.about;
      case SettingEnum.deleteAccount:
        return L10n.of(context)!.deleteAccount;
      case SettingEnum.logout:
        return L10n.of(context)!.logout;
      case SettingEnum.profile:
        return L10n.of(context)!.profile;
      case SettingEnum.dataAndStorage:
        return L10n.of(context)!.dataAndStorage;
    }
  }

  IconData iconLeading() {
    switch (this) {
      case SettingEnum.chatSettings:
        return Icons.chat_bubble_outline_outlined;
      case SettingEnum.personalization:
        return Icons.palette_outlined;
      case SettingEnum.privacyAndSecurity:
        return Icons.lock_outline;
      case SettingEnum.notificationAndSounds:
        return Icons.notifications_none;
      case SettingEnum.chatFolders:
        return Icons.folder_outlined;
      case SettingEnum.archive:
        return Icons.archive_outlined;
      case SettingEnum.appLanguage:
        return Icons.language;
      case SettingEnum.devices:
        return Icons.devices;
      case SettingEnum.help:
        return Icons.question_mark;
      case SettingEnum.about:
        return Icons.privacy_tip_outlined;
      case SettingEnum.deleteAccount:
        return Icons.delete_outline;
      case SettingEnum.logout:
        return Icons.logout_outlined;
      case SettingEnum.profile:
        return Icons.person_outline;
      case SettingEnum.dataAndStorage:
        return Icons.data_usage;
    }
  }

  Color? iconColor(BuildContext context) {
    switch (this) {
      case SettingEnum.deleteAccount:
      case SettingEnum.logout:
        return Theme.of(context).colorScheme.error;
      default:
        return Theme.of(context).colorScheme.onSurfaceVariant;
    }
  }

  Color? titleColor(BuildContext context) {
    switch (this) {
      case SettingEnum.deleteAccount:
        return Theme.of(context).colorScheme.error;
      default:
        return Theme.of(context).colorScheme.onSurface;
    }
  }

  bool get isHideTrailingIcon =>
      this == SettingEnum.logout || this == SettingEnum.deleteAccount;
}
