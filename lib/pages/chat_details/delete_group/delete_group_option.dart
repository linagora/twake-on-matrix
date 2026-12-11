import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:linagora_design_flutter/colors/linagora_sys_colors.dart';
import 'package:twake_chat/config/go_routes/app_routes.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/chat_details/chat_details_edit_option.dart';
import 'package:twake_chat/pages/chat_details/delete_group/delete_group_controller.dart';
import 'package:twake_chat/utils/dialog/twake_dialog.dart';
import 'package:twake_chat/utils/platform_infos.dart';
import 'package:twake_chat/utils/twake_snackbar.dart';

class DeleteGroupOption extends ConsumerWidget {
  const DeleteGroupOption({
    super.key,
    required this.roomId,
    required this.groupName,
  });

  final String roomId;

  final String groupName;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final canDelete =
        ref.watch(deleteGroupControllerProvider(roomId)).value ?? false;
    if (!canDelete) return const SizedBox.shrink();
    final l10n = L10n.of(context)!;
    final errorColor = Theme.of(context).colorScheme.error;
    return ChatDetailsEditOption(
      title: l10n.deleteGroup,
      subtitle: l10n.deleteGroupSubtitle,
      leading: Icons.delete_outline,
      titleColor: errorColor,
      leadingIconColor: errorColor,
      onTap: () => _delete(context, ref),
    );
  }

  Future<void> _delete(BuildContext context, WidgetRef ref) async {
    final l10n = L10n.of(context)!;
    final confirmResult = await showConfirmAlertDialog(
      context: context,
      title: l10n.deleteGroupTitle,
      message: l10n.deleteGroupDescription(groupName),
      okLabel: l10n.delete,
      cancelLabel: l10n.cancel,
      okLabelButtonColor: LinagoraSysColors.material().error,
      okTextColor: LinagoraSysColors.material().onError,
      showCloseButton: PlatformInfos.isDesktop,
    );
    if (confirmResult != ConfirmResult.ok) return;
    await _run(context, ref);
  }

  Future<void> _run(BuildContext context, WidgetRef ref) async {
    if (!context.mounted) return;
    final l10n = L10n.of(context)!;
    final progress = ValueNotifier<String?>(null);
    TwakeDialog.showLoadingDialog(context, title: progress);
    final DeleteGroupOutcome outcome;
    try {
      outcome = await ref
          .read(deleteGroupControllerProvider(roomId).notifier)
          .delete(
            onRemovingMember: (current, total) =>
                progress.value = l10n.deleteGroupRemovingMember(current, total),
          );
    } finally {
      if (context.mounted) TwakeDialog.hideLoadingDialog(context);
      progress.dispose();
    }
    if (!context.mounted) return;
    switch (outcome) {
      case DeleteGroupOutcome.deleted:
        const RoomsRoute().go(context);
      case DeleteGroupOutcome.membersNotRemoved:
        _showFailure(context, ref, l10n.deleteGroupMembersNotRemoved);
      case DeleteGroupOutcome.failed:
        _showFailure(context, ref, l10n.deleteGroupFailed);
    }
  }

  void _showFailure(BuildContext context, WidgetRef ref, String message) {
    TwakeSnackBar.showError(
      context,
      message,
      onRetry: () => _run(context, ref),
    );
  }
}
