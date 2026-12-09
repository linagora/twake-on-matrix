import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/profile_info/profile_info_body/profile_info_body_view_style.dart';
import 'package:flutter/material.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';

enum ProfileInfoActions {
  sendMessage,
  downgradeToReadOnly,
  removeFromGroup,
  transferOwnership,
  reportUser;

  String label(BuildContext context) {
    final L10n l10n = L10n.of(context)!;
    switch (this) {
      case ProfileInfoActions.sendMessage:
        return l10n.sendMessage;
      case ProfileInfoActions.removeFromGroup:
        return l10n.removeFromGroup;
      case ProfileInfoActions.downgradeToReadOnly:
        return l10n.downgradeToReadOnly;
      case ProfileInfoActions.transferOwnership:
        return l10n.transferOwnership;
      case ProfileInfoActions.reportUser:
        return l10n.reportUser;
    }
  }

  TextStyle textStyle(BuildContext context) {
    final TextTheme textTheme = Theme.of(context).textTheme;
    switch (this) {
      case ProfileInfoActions.sendMessage:
        return textTheme.labelLarge!.copyWith(
          color: Theme.of(context).colorScheme.onPrimary,
        );
      case ProfileInfoActions.removeFromGroup:
        return textTheme.labelLarge!.copyWith(
          color: Theme.of(context).colorScheme.error,
        );
      case ProfileInfoActions.downgradeToReadOnly:
      case ProfileInfoActions.transferOwnership:
      case ProfileInfoActions.reportUser:
        return textTheme.labelLarge!.copyWith(
          color: Theme.of(context).colorScheme.primary,
        );
    }
  }

  Decoration? decoration(BuildContext context) {
    switch (this) {
      case ProfileInfoActions.sendMessage:
        return BoxDecoration(
          color: Theme.of(context).colorScheme.primary,
          borderRadius: BorderRadius.circular(100),
        );
      case ProfileInfoActions.removeFromGroup:
      case ProfileInfoActions.downgradeToReadOnly:
      case ProfileInfoActions.transferOwnership:
      case ProfileInfoActions.reportUser:
        return null;
    }
  }

  EdgeInsetsGeometry padding(BuildContext context) {
    switch (this) {
      case ProfileInfoActions.sendMessage:
        return const EdgeInsets.only(top: 16, bottom: 8);
      case ProfileInfoActions.removeFromGroup:
        return const EdgeInsets.only(top: 8, bottom: 8);
      case ProfileInfoActions.downgradeToReadOnly:
      case ProfileInfoActions.transferOwnership:
      case ProfileInfoActions.reportUser:
        return const EdgeInsets.only(bottom: 8);
    }
  }

  Divider? divider(BuildContext context) {
    switch (this) {
      case ProfileInfoActions.removeFromGroup:
      case ProfileInfoActions.transferOwnership:
        return Divider(
          thickness: ProfileInfoBodyViewStyle.bigDividerThickness,
          color: Theme.of(context).colorScheme.outlineVariant,
        );
      case ProfileInfoActions.sendMessage:
      case ProfileInfoActions.downgradeToReadOnly:
      case ProfileInfoActions.reportUser:
        return null;
    }
  }

  Icon? iconOf(BuildContext context) {
    switch (this) {
      case ProfileInfoActions.sendMessage:
        return Icon(
          Icons.chat_bubble,
          size: 15,
          color: Theme.of(context).colorScheme.onPrimary,
        );
      case ProfileInfoActions.removeFromGroup:
        return Icon(
          Icons.delete_outline_outlined,
          color: Theme.of(context).colorScheme.error,
        );
      case ProfileInfoActions.reportUser:
        return Icon(
          Icons.flag_outlined,
          color: Theme.of(context).colorScheme.primary,
        );
      case ProfileInfoActions.downgradeToReadOnly:
      case ProfileInfoActions.transferOwnership:
        return null;
    }
  }

  Icon? icon() {
    switch (this) {
      case ProfileInfoActions.sendMessage:
        return Icon(
          Icons.chat_bubble,
          size: 15,
          color: LinagoraSysColors.material().onPrimary,
        );
      case ProfileInfoActions.removeFromGroup:
        return Icon(
          Icons.delete_outline_outlined,
          color: LinagoraSysColors.material().error,
        );
      case ProfileInfoActions.reportUser:
        return Icon(
          Icons.flag_outlined,
          color: LinagoraSysColors.material().primary,
        );
      case ProfileInfoActions.downgradeToReadOnly:
      case ProfileInfoActions.transferOwnership:
        return null;
    }
  }
}
