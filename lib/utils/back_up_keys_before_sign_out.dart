import 'package:twake_chat/domain/chat_backup/entities/room_keys_backup_result.dart';
import 'package:twake_chat/pages/settings_dashboard/settings/key_backup_failed_dialog.dart';
import 'package:twake_chat/utils/dialog/twake_dialog.dart';
import 'package:twake_chat/widgets/twake_app.dart';

/// Whether the sign-out may go on.
Future<bool> backUpKeysBeforeSignOut({
  required Future<RoomKeysBackupResult> Function() backUp,
  required void Function(Object error, StackTrace stackTrace) onError,
  required bool Function() isStillNeeded,
}) async {
  while (true) {
    final backup = await TwakeDialog.showFutureLoadingDialogFullScreen(
      future: () async {
        try {
          return await backUp();
        } catch (e, s) {
          onError(e, s);
          return RoomKeysBackupResult.failed;
        }
      },
    );
    if (!isStillNeeded()) return false;
    final result = backup.result ?? RoomKeysBackupResult.failed;
    if (result == RoomKeysBackupResult.saved) return true;
    final context = TwakeApp.routerKey.currentContext;
    if (context == null || !context.mounted) return false;
    final choice = await showKeyBackupFailedDialog(
      context,
      isLocked: result == RoomKeysBackupResult.locked,
    );
    switch (choice) {
      case KeyBackupFailedChoice.retry:
        continue;
      case KeyBackupFailedChoice.signOutAnyway:
        return isStillNeeded();
      case KeyBackupFailedChoice.cancel:
        return false;
    }
  }
}
