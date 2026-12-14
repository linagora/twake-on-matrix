import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/providers/active_matrix_client_provider.dart';
import 'package:twake_chat/providers/analytics/analytics_providers.dart';
import 'package:twake_chat/utils/twake_snackbar.dart';

/// The switch of the usage measurement: the same consent as the banner. It
/// does not show where the homeserver has no side service.
class AnalyticsConsentTile extends ConsumerWidget {
  const AnalyticsConsentTile({super.key});

  /// The error toast outlives this screen: its retry needs [save] alone, and
  /// [context] only to show the next error.
  static Future<void> _answer(
    BuildContext context,
    Future<void> Function() save,
  ) async {
    try {
      await save();
    } catch (_) {
      // The switch goes back to what is stored; the user is told.
      if (!context.mounted) return;
      TwakeSnackBar.showError(
        context,
        L10n.of(context)!.analyticsConsentNotSaved,
        onRetry: () => unawaited(_answer(context, save)),
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = ref.watch(analyticsConsentControllerProvider).value;
    if (status == null || !status.available) return const SizedBox.shrink();
    final l10n = L10n.of(context)!;
    final controller = ref.read(analyticsConsentControllerProvider.notifier);
    final language = Localizations.localeOf(context).languageCode;
    return SwitchListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(l10n.analyticsUsageMeasurement),
      subtitle: Text(l10n.analyticsUsageMeasurementDescription),
      value: status.granted,
      onChanged: (granted) {
        final account = ref.read(activeMatrixClientProvider)?.userID;
        unawaited(
          _answer(
            context,
            () => controller.answer(
              granted: granted,
              language: language,
              account: account,
            ),
          ),
        );
      },
    );
  }
}
