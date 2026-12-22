import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:twake_chat/domain/private_receipts/exceptions/private_receipts_exception.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/settings_dashboard/settings/settings_item_builder.dart';
import 'package:twake_chat/pages/settings_dashboard/settings_security/providers/private_receipts_controller.dart';
import 'package:twake_chat/utils/twake_snackbar.dart';

class PrivateReceiptsTile extends ConsumerWidget {
  const PrivateReceiptsTile({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = L10n.of(context)!;
    final receipts = ref.watch(privateReceiptsControllerProvider);
    final enabled = receipts.enabled ?? false;
    final onChanged = receipts.canChange
        ? (bool wanted) => _save(context, ref, enabled: wanted)
        : null;
    return MergeSemantics(
      child: SettingsItemBuilder(
        title: l10n.privateReadReceipts,
        titleColor: Theme.of(context).colorScheme.onSurface,
        subtitle: l10n.privateReadReceiptsHelp,
        leading: Icons.done_all,
        leadingIconColor: LinagoraRefColors.material().tertiary[30],
        onTap: onChanged == null ? null : () => onChanged(!enabled),
        trailingWidget: Switch.adaptive(
          key: const ValueKey('private_receipts_switch'),
          value: enabled,
          onChanged: onChanged,
        ),
      ),
    );
  }

  Future<void> _save(
    BuildContext context,
    WidgetRef ref, {
    required bool enabled,
  }) async {
    try {
      await ref
          .read(privateReceiptsControllerProvider.notifier)
          .save(enabled: enabled);
    } on PrivateReceiptsSaveFailed {
      if (!context.mounted) return;
      TwakeSnackBar.show(
        context,
        L10n.of(context)!.privateReadReceiptsSaveFailed,
      );
    }
  }
}
