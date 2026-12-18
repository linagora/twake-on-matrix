import 'dart:async';

import 'package:twake_chat/di/global/get_it_initializer.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';
import 'package:flutter/material.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/widgets/twake_components/twake_toast/twake_toast.dart';
import 'package:twake_chat/widgets/twake_components/twake_toast/twake_toast_style.dart';

class TwakeSnackBarStyle {
  static ResponsiveUtils responsiveUtils = getIt.get<ResponsiveUtils>();

  static double? widthSnackBar(BuildContext context) {
    if (responsiveUtils.isDesktopPlatformWide(context)) {
      return 334;
    } else {
      return null;
    }
  }
}

class TwakeSnackBar {
  static ScaffoldFeatureController<SnackBar, SnackBarClosedReason>? _latest;

  static void showError(
    BuildContext context,
    String message, {
    VoidCallback? onRetry,
  }) {
    show(
      context,
      message,
      kind: TwakeToastKind.error,
      action: onRetry == null
          ? null
          : TwakeToastAction(
              label: L10n.of(context)!.retry,
              onPressed: onRetry,
            ),
    );
  }

  /// Takes [toast] off the screen or out of the queue, unless a later toast
  /// already replaced it.
  static void dismiss(
    ScaffoldMessengerState messenger,
    ScaffoldFeatureController<SnackBar, SnackBarClosedReason> toast,
  ) {
    // Without animations this rebuilds at once, which a locked tree refuses.
    scheduleMicrotask(() {
      if (messenger.mounted && identical(toast, _latest)) {
        messenger.clearSnackBars();
      }
    });
  }

  /// Null when the screen is gone: a toast can end an async task that outlives
  /// its page.
  static ScaffoldFeatureController<SnackBar, SnackBarClosedReason>? show(
    BuildContext context,
    String message, {
    Duration? duration,
    TwakeToastKind? kind,
    TwakeToastAction? action,
  }) {
    if (!context.mounted) return null;
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (messenger == null) return null;
    final toast = TwakeToast(
      message: message,
      kind: kind,
      action: action == null
          ? null
          : TwakeToastAction(
              label: action.label,
              onPressed: () {
                messenger.hideCurrentSnackBar();
                action.onPressed();
              },
            ),
      onClose: messenger.hideCurrentSnackBar,
      closeTooltip: L10n.of(context)?.close,
    );

    messenger.clearSnackBars();
    return _latest = messenger.showSnackBar(
      SnackBar(
        width: TwakeSnackBarStyle.widthSnackBar(context),
        padding: EdgeInsets.zero,
        backgroundColor: Colors.transparent,
        elevation: 0,
        duration: duration ?? TwakeToastStyle.autoCloseDuration,
        persist: duration == null && toast.isPersistent,
        content: toast,
      ),
    );
  }
}
