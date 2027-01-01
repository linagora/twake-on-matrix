import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:twake_chat/domain/gif_autoplay/exceptions/gif_autoplay_exception.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/settings_dashboard/settings_chat/gif_autoplay_setting_controller.dart';
import 'package:twake_chat/providers/gif_autoplay_provider.dart';
import 'package:twake_chat/utils/twake_snackbar.dart';

class GifAutoplaySettingTile extends ConsumerWidget {
  const GifAutoplaySettingTile({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final wanted = ref.watch(gifAutoplaySettingControllerProvider);
    final stored = ref.watch(gifAutoplayProvider).value;
    return SwitchListTile.adaptive(
      value: wanted?.enabled ?? stored ?? false,
      title: Text(L10n.of(context)!.gifAutoplay),
      onChanged: stored == null || wanted?.saving == true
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
          .read(gifAutoplaySettingControllerProvider.notifier)
          .save(enabled: enabled);
    } on GifAutoplaySaveFailed {
      if (!context.mounted) return;
      TwakeSnackBar.show(context, L10n.of(context)!.oopsSomethingWentWrong);
    }
  }
}
