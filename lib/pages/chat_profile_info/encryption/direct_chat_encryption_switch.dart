import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:twake_chat/domain/group_info/exceptions/group_info_exception.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/chat_profile_info/encryption/direct_chat_encryption_controller.dart';
import 'package:twake_chat/utils/dialog/twake_dialog.dart';
import 'package:twake_chat/utils/localized_exception_extension.dart';
import 'package:twake_chat/utils/twake_snackbar.dart';

class DirectChatEncryptionSwitch extends ConsumerStatefulWidget {
  const DirectChatEncryptionSwitch({
    super.key,
    required this.roomId,
    this.padding,
  });

  final String roomId;

  final EdgeInsets? padding;

  @override
  ConsumerState<DirectChatEncryptionSwitch> createState() =>
      _DirectChatEncryptionSwitchState();
}

class _DirectChatEncryptionSwitchState
    extends ConsumerState<DirectChatEncryptionSwitch> {
  bool _isPending = false;

  Future<void> _onChanged(bool _) async {
    if (_isPending) return;
    setState(() => _isPending = true);
    final isAccepted = await _isConfirmed() && await _enable();
    if (isAccepted || !mounted) return;
    setState(() => _isPending = false);
  }

  Future<bool> _isConfirmed() async {
    final l10n = L10n.of(context)!;
    final answer = await showConfirmAlertDialog(
      context: context,
      title: l10n.areYouSure,
      message: l10n.enableEncryptionWarning,
      okLabel: l10n.confirmEnableEncryption,
      cancelLabel: l10n.cancel,
      isArrangeActionButtonsVertical: true,
    );
    return mounted && answer == ConfirmResult.ok;
  }

  Future<bool> _enable() async {
    try {
      await ref
          .read(directChatEncryptionControllerProvider(widget.roomId).notifier)
          .enable();
      return true;
    } on GroupInfoException catch (e) {
      if (mounted) TwakeSnackBar.show(context, e.toLocalizedString(context));
      return false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final encryption = ref
        .watch(directChatEncryptionControllerProvider(widget.roomId))
        .value;
    if (encryption == null) return const SizedBox.shrink();
    final l10n = L10n.of(context)!;
    return LinagoraSettingItem.selectable(
      title: l10n.directChatEncryption,
      subtitle: l10n.directChatEncryptionDescription,
      subtitleMaxLines: null,
      leadingIcon: Icons.key_outlined,
      padding: widget.padding,
      value: encryption.isEncrypted,
      enabled: encryption.canEnable && !_isPending,
      onChanged: _onChanged,
    );
  }
}
