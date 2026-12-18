import 'package:flutter/widgets.dart';
import 'package:twake_chat/config/go_routes/app_routes.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/saved_messages/open_saved_messages_state.dart';
import 'package:twake_chat/utils/dialog/twake_dialog.dart';
import 'package:twake_chat/utils/twake_snackbar.dart';

void onOpenSavedMessagesStateChanged(
  BuildContext context,
  OpenSavedMessagesState? previous,
  OpenSavedMessagesState next, {
  required VoidCallback onRetry,
}) {
  if (previous is OpenSavedMessagesOpening) {
    TwakeDialog.hideLoadingDialog(context);
  }
  switch (next) {
    case OpenSavedMessagesOpening():
      TwakeDialog.showLoadingDialog(context);
    case OpenSavedMessagesFailed():
      TwakeSnackBar.showError(
        context,
        L10n.of(context)!.savedMessagesRoomFailed,
        onRetry: onRetry,
      );
    case OpenSavedMessagesOpened(:final roomId):
      RoomRoute(roomid: roomId).push(context);
    case OpenSavedMessagesIdle():
      break;
  }
}
