import 'package:twake_chat/domain/chat_backup/entities/room_keys_backup_result.dart';
import 'package:twake_chat/pages/settings_dashboard/settings/key_backup_failed_dialog.dart';
import 'package:twake_chat/utils/dialog/twake_dialog.dart';
import 'package:twake_chat/widgets/twake_app.dart';

/// Whether the sign-out may go on.
Future<bool> backUpKeysBeforeSignOut({
  required Future<RoomKeysBackupResult> Function() backUp,
  required void Function(Object error, StackTrace stackTrace) onError,
  required bool Function() isStillNeeded,
  String? otherAccountId,
}) async {
  while (true) {
    final result = await _backUpBehindLoading(backUp, onError);
    if (!isStillNeeded()) return false;
    if (result == RoomKeysBackupResult.saved) return true;
    final choice = await _askAfterFailure(result, otherAccountId);
    if (choice == KeyBackupFailedChoice.retry) continue;
    return choice == KeyBackupFailedChoice.signOutAnyway && isStillNeeded();
  }
}

Future<RoomKeysBackupResult> _backUpBehindLoading(
  Future<RoomKeysBackupResult> Function() backUp,
  void Function(Object error, StackTrace stackTrace) onError,
) async {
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
  return backup.result ?? RoomKeysBackupResult.failed;
}

Future<KeyBackupFailedChoice> _askAfterFailure(
  RoomKeysBackupResult result,
  String? otherAccountId,
) async {
  final context = TwakeApp.routerKey.currentContext;
  if (context == null || !context.mounted) return KeyBackupFailedChoice.cancel;
  return showKeyBackupFailedDialog(
    context,
    isLocked: result == RoomKeysBackupResult.locked,
    otherAccountId: otherAccountId,
  );
}
