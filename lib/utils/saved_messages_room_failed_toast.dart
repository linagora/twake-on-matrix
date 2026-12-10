import 'package:flutter/material.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/utils/twake_snackbar.dart';

void showSavedMessagesRoomFailed(
  BuildContext context, {
  required VoidCallback onRetry,
}) => TwakeSnackBar.showError(
  context,
  L10n.of(context)!.savedMessagesRoomFailed,
  onRetry: onRetry,
);
