import 'dart:async';

import 'package:flutter/material.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/utils/twake_snackbar.dart';

/// Runs [save]; when it fails, tells the user and offers to run it again.
/// The toast outlives the screen: its retry needs [save] alone, and [context]
/// only to show the next error.
Future<void> saveAnalyticsConsent(
  BuildContext context,
  Future<void> Function() save,
) async {
  try {
    await save();
  } catch (_) {
    if (!context.mounted) return;
    TwakeSnackBar.showError(
      context,
      L10n.of(context)!.analyticsConsentNotSaved,
      onRetry: () => unawaited(saveAnalyticsConsent(context, save)),
    );
  }
}
