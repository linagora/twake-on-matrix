import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/providers/personalization/display_preferences_controller.dart';

/// Shows whether the app is in high contrast now, whoever asked for it: the
/// system or an earlier choice. A tap makes it a choice.
class HighContrastTile extends ConsumerWidget {
  const HighContrastTile({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => SwitchListTile(
    contentPadding: EdgeInsets.zero,
    title: Text(L10n.of(context)!.highContrast),
    value: MediaQuery.highContrastOf(context),
    onChanged: ref
        .read(displayPreferencesControllerProvider.notifier)
        .setHighContrast,
  );
}
