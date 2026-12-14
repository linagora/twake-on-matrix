import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:linagora_design_flutter/style/linagora_text_style.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/providers/active_matrix_client_provider.dart';
import 'package:twake_chat/providers/analytics/analytics_providers.dart';
import 'package:twake_chat/utils/adaptive_bottom_sheet.dart';

/// Asks for the usage measurement once per run of the app and per account, when
/// the user has not answered, then reports the settings snapshot if the answer is yes. The
/// caller runs it once the first sync is done.
abstract final class AnalyticsConsentPrompt {
  static final _asked = <String?>{};

  static Future<void> afterFirstSync(BuildContext context) async {
    final container = ProviderScope.containerOf(context, listen: false);
    final account = container.read(activeMatrixClientProvider)?.userID;
    if (!_asked.add(account)) return;
    final controller = container.read(
      analyticsConsentControllerProvider.notifier,
    );
    final language = Localizations.localeOf(context).languageCode;
    if (await controller.needsAsking() && context.mounted) {
      final granted = await showAdaptiveBottomSheet<bool>(
        context: context,
        builder: (_) => const _ConsentSheet(),
      );
      if (granted != null) {
        await _save(
          () => controller.answer(
            granted: granted,
            language: language,
            account: account,
          ),
        );
      }
    }
    await controller.reportSettingsSnapshot(language: language);
  }

  /// Closed without a choice: nothing is stored, it is asked next run. A
  /// choice that cannot be saved is asked again next run too.
  static Future<void> _save(Future<void> Function() answer) async {
    try {
      await answer();
    } catch (_) {
      // Nothing is stored: the user is asked again at the next run.
    }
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
            Text(
              l10n.analyticsBannerText,
              style: LinagoraTextStyle.material().bodyMedium,
            ),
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
