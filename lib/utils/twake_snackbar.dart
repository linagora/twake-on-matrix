import 'package:twake_chat/di/global/get_it_initializer.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';
import 'package:flutter/material.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/widgets/twake_components/twake_toast/twake_toast.dart';

class TwakeSnackBarStyle {
  static ResponsiveUtils responsiveUtils = getIt.get<ResponsiveUtils>();

  static const Duration persistentDuration = Duration(days: 1);

  static double? widthSnackBar(BuildContext context) {
    if (responsiveUtils.isDesktopPlatformWide(context)) {
      return 334;
    } else {
      return null;
    }
  }
}

class TwakeSnackBar {
  static void show(
    BuildContext context,
    String message, {
    Duration? duration,
    TwakeToastKind? kind,
    TwakeToastAction? action,
  }) {
    final messenger = ScaffoldMessenger.of(context);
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
    messenger.showSnackBar(
      SnackBar(
        width: TwakeSnackBarStyle.widthSnackBar(context),
        padding: EdgeInsets.zero,
        backgroundColor: Colors.transparent,
        elevation: 0,
        // A SnackBar always has a timer; a persistent toast outlives any use.
        duration:
            duration ??
            toast.autoCloseDuration ??
            TwakeSnackBarStyle.persistentDuration,
        content: toast,
      ),
    );
  }
}
