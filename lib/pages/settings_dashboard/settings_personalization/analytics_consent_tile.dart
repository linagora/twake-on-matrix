import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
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
    return SwitchListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(l10n.analyticsUsageMeasurement),
      subtitle: Text(l10n.analyticsUsageMeasurementDescription),
      value: status.granted,
      onChanged: (granted) => ref
          .read(analyticsConsentControllerProvider.notifier)
          .answer(granted: granted),
    );
  }
}
