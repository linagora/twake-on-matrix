import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/providers/analytics/analytics_providers.dart';

/// Asks for the usage measurement once per run of the app, when the user has
/// not answered, then reports the settings snapshot if the answer is yes. The
/// caller runs it once the first sync is done.
abstract final class AnalyticsConsentPrompt {
  static bool _asked = false;

  static Future<void> afterFirstSync(BuildContext context) async {
    if (_asked) return;
    _asked = true;
    final container = ProviderScope.containerOf(context, listen: false);
    final controller = container.read(
      analyticsConsentControllerProvider.notifier,
    );
    if (await controller.needsAsking() && context.mounted) {
      final granted = await showModalBottomSheet<bool>(
        context: context,
        builder: (_) => const _ConsentSheet(),
      );
      // Closed without a choice: nothing is stored, it is asked next run.
      if (granted != null) await controller.answer(granted: granted);
    }
    if (!context.mounted) return;
    controller.reportSettingsSnapshot(
      language: Localizations.localeOf(context).languageCode,
    );
  }
}

class _ConsentSheet extends StatelessWidget {
  const _ConsentSheet();

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context)!;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 16,
          children: [
            Text(l10n.analyticsBannerText),
            Row(
              spacing: 12,
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.of(context).pop(false),
                    child: Text(l10n.analyticsNoThanks),
                  ),
                ),
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.of(context).pop(true),
                    child: Text(l10n.analyticsAllow),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
