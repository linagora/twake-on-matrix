import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:twake_chat/domain/direct_chat/exceptions/unblock_user_exception.dart';
import 'package:twake_chat/domain/direct_chat/usecases/unblock_user_usecase.provider.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/utils/dialog/twake_dialog.dart';
import 'package:twake_chat/utils/platform_infos.dart';
import 'package:twake_chat/utils/twake_snackbar.dart';

mixin UnblockUserMixin<T extends ConsumerStatefulWidget> on ConsumerState<T> {
  Future<void> onTapUnblockUser({
    required String displayName,
    required String userID,
  }) async {
    // Read before the dialog: the account may be switched while it is open.
    final unblockUser = ref.read(unblockUserUseCaseProvider);
    final l10n = L10n.of(context)!;
    final confirmResult = await showConfirmAlertDialog(
      context: context,
      title: l10n.unblockUsername(displayName),
      message: l10n.unblockDescriptionDialog,
      okLabel: l10n.unblock,
      cancelLabel: l10n.cancel,
      showCloseButton: PlatformInfos.isDesktop,
    );
    if (confirmResult == ConfirmResult.cancel) return;
    if (mounted) TwakeDialog.showLoadingDialog(context);
    String? failure;
    try {
      await unblockUser.execute(userID);
    } on UnblockUserException catch (e) {
      failure = _unblockFailureText(l10n, e, userID);
    } finally {
      if (mounted) TwakeDialog.hideLoadingDialog(context);
    }
    if (failure != null && mounted) TwakeSnackBar.show(context, failure);
  }

  String _unblockFailureText(
    L10n l10n,
    UnblockUserException failure,
    String userID,
  ) => switch (failure) {
    UnblockUserInvalidIdException() => l10n.userIsNotAValidMxid(userID),
    UnblockUserNotBlockedException() => l10n.userNotFoundInIgnoreList(userID),
    UnblockUserForbiddenException() => l10n.permissionErrorUnblockUser,
    UnblockUserFailedException(:final cause) => cause.toString(),
  };
}
