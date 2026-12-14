import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/analytics/save_analytics_consent.dart';
import 'package:twake_chat/providers/active_matrix_client_provider.dart';
import 'package:twake_chat/providers/analytics/analytics_providers.dart';

/// The switch of the usage measurement: the same consent as the banner. It
/// does not show where the homeserver has no side service.
class AnalyticsConsentTile extends ConsumerWidget {
  const AnalyticsConsentTile({super.key});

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
          saveAnalyticsConsent(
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
