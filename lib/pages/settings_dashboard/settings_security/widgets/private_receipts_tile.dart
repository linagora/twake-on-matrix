import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:twake_chat/domain/private_receipts/exceptions/private_receipts_exception.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/settings_dashboard/settings_security/providers/private_receipts_provider.dart';
import 'package:twake_chat/utils/twake_snackbar.dart';

class PrivateReceiptsTile extends ConsumerWidget {
  const PrivateReceiptsTile({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = L10n.of(context)!;
    final stored = ref.watch(privateReceiptsProvider).value;
    final wanted = ref.watch(privateReceiptsSavingProvider);
    return SwitchListTile.adaptive(
      key: const ValueKey('private_receipts_switch'),
      value: wanted ?? stored ?? false,
      title: Text(l10n.privateReadReceipts),
      subtitle: Text(l10n.privateReadReceiptsHelp),
      onChanged: stored == null || wanted != null
          ? null
          : (enabled) => _save(context, ref, enabled: enabled),
    );
  }

  Future<void> _save(
    BuildContext context,
    WidgetRef ref, {
    required bool enabled,
  }) async {
    try {
      await ref
          .read(privateReceiptsSavingProvider.notifier)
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
