import 'package:animations/animations.dart';
import 'package:flutter/material.dart';
import 'package:linagora_design_flutter/dialog/confirmation_dialog_builder.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';

enum KeyBackupFailedChoice { retry, signOutAnyway, cancel }

Future<KeyBackupFailedChoice> showKeyBackupFailedDialog(
  BuildContext context,
) async {
  final l10n = L10n.of(context)!;
  final choice = await showModal<KeyBackupFailedChoice>(
    context: context,
    useRootNavigator: false,
    builder: (context) {
      void choose(KeyBackupFailedChoice choice) =>
          Navigator.of(context).pop(choice);
      return ConfirmationDialogBuilder(
        title: l10n.keyBackupFailedTitle,
        textContent: l10n.keyBackupFailedMessage,
        confirmText: l10n.retry,
        cancelText: l10n.signOutAnyway,
        cancelLabelButtonColor: LinagoraSysColors.material().error,
        isArrangeActionButtonsVertical: true,
        isScrollContentEnabled: true,
        onConfirmButtonAction: () => choose(KeyBackupFailedChoice.retry),
        onCancelButtonAction: () => choose(KeyBackupFailedChoice.signOutAnyway),
        onCloseButtonAction: () => choose(KeyBackupFailedChoice.cancel),
      );
    },
  );
  return choice ?? KeyBackupFailedChoice.cancel;
}
