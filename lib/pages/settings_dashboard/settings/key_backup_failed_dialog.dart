import 'package:animations/animations.dart';
import 'package:flutter/material.dart';
import 'package:linagora_design_flutter/dialog/confirmation_dialog_builder.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';

enum KeyBackupFailedChoice { retry, signOutAnyway, cancel }

Future<KeyBackupFailedChoice> showKeyBackupFailedDialog(
  BuildContext context, {
  required bool isLocked,
}) async {
  final l10n = L10n.of(context)!;
  final choice = await showModal<KeyBackupFailedChoice>(
    context: context,
    useRootNavigator: false,
    builder: (context) {
      void choose(KeyBackupFailedChoice choice) =>
          Navigator.of(context).pop(choice);
      return ConfirmationDialogBuilder(
        title: isLocked ? l10n.keyBackupLockedTitle : l10n.keyBackupFailedTitle,
        textContent: isLocked
            ? l10n.keyBackupLockedMessage
            : l10n.keyBackupFailedMessage,
        confirmText: isLocked ? l10n.cancel : l10n.retry,
        cancelText: l10n.signOutAnyway,
        cancelLabelButtonColor: Theme.of(context).colorScheme.error,
        isArrangeActionButtonsVertical: true,
        isScrollContentEnabled: true,
        onConfirmButtonAction: () => choose(
          isLocked ? KeyBackupFailedChoice.cancel : KeyBackupFailedChoice.retry,
        ),
        onCancelButtonAction: () => choose(KeyBackupFailedChoice.signOutAnyway),
        onCloseButtonAction: () => choose(KeyBackupFailedChoice.cancel),
      );
    },
  );
  return choice ?? KeyBackupFailedChoice.cancel;
}
