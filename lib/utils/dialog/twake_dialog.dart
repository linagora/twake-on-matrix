import 'dart:async';
import 'package:animations/animations.dart';
import 'package:twake_chat/config/themes.dart';
import 'package:twake_chat/di/global/get_it_initializer.dart';
import 'package:twake_chat/pages/bootstrap/init_client_dialog.dart';
import 'package:twake_chat/presentation/widget_keys/widget_keys.dart';
import 'package:twake_chat/generated/assets.gen.dart';
import 'package:twake_chat/utils/localized_exception_extension.dart';
import 'package:twake_chat/utils/platform_infos.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';
import 'package:twake_chat/widgets/twake_app.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:future_loading_dialog/future_loading_dialog.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:linagora_design_flutter/dialog/confirmation_dialog_builder.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:lottie/lottie.dart';
import 'package:matrix/matrix.dart';

class TwakeDialog {
  static const double maxWidthLoadingDialogWeb = 448;

  static const double lottieSizeWeb = 80;

  static const double lottieSizeMobile = 48;

  static ResponsiveUtils responsiveUtils = getIt.get<ResponsiveUtils>();

  static const double maxWidthDialogButtonMobile = 112;

  static const double maxWidthDialogButtonWeb = 128;

  static const int defaultMaxLinesMessage = 3;

  static Key get showConfirmAlertDialogKey =>
      DialogKeys.showConfirmAlertDialog.key;

  static void hideLoadingDialog(BuildContext context) {
    if (PlatformInfos.isDesktop) {
      if (TwakeApp.routerKey.currentContext != null) {
        Navigator.pop(TwakeApp.routerKey.currentContext!);
      } else {
        Navigator.pop(context);
      }
    } else {
      Navigator.pop(context);
    }
  }

  static void showLoadingTwakeWelcomeDialog(BuildContext context) {
    showGeneralDialog(
      barrierColor: LinagoraSysColors.material().onPrimary,
      useRootNavigator: false,
      transitionDuration: TwakeThemes.animationDuration,
      transitionBuilder: (context, animation, secondaryAnimation, child) {
        return FadeTransition(
          opacity: CurvedAnimation(
            parent: animation,
            curve: TwakeThemes.animationCurve,
          ),
          child: const PopScope(
            canPop: false,
            child: ProgressDialog(lottieSize: lottieSizeMobile),
          ),
        );
      },
      context: context,
      pageBuilder: (c, a1, a2) {
        return const SizedBox();
      },
    );
  }

  static void showLoadingDialog(
    BuildContext context, {
    ValueListenable<String?>? title,
  }) {
    showGeneralDialog(
      barrierColor: LinagoraSysColors.material().onPrimary.withOpacity(0.75),
      useRootNavigator: PlatformInfos.isDesktop,
      transitionDuration: TwakeThemes.animationDuration,
      transitionBuilder: (context, animation, secondaryAnimation, child) {
        return FadeTransition(
          opacity: CurvedAnimation(
            parent: animation,
            curve: TwakeThemes.animationCurve,
          ),
          child: PopScope(
            canPop: false,
            child: ProgressDialog(
              lottieSize: PlatformInfos.isDesktop
                  ? lottieSizeWeb
                  : lottieSizeMobile,
              title: title,
            ),
          ),
        );
      },
      context: context,
      pageBuilder: (c, a1, a2) {
        return const SizedBox();
      },
    );
  }

  static Future<LoadingDialogResult<T>> showFutureLoadingDialogFullScreen<T>({
    required Future<T> Function() future,
  }) async {
    final twakeContext = TwakeApp.routerKey.currentContext;
    if (twakeContext == null) {
      Logs().e(
        'TwakeLoadingDialog()::showFutureLoadingDialogFullScreen - Twake context is null',
      );
      return LoadingDialogResult<T>(
        error: Exception('FutureDialog canceled'),
        stackTrace: StackTrace.current,
      );
    }

    // The package's error page shows the raw exception, so it never gets one.
    Future<LoadingDialogResult<T>> capture() async {
      try {
        return LoadingDialogResult<T>(result: await future());
      } catch (e, s) {
        return LoadingDialogResult<T>(error: e, stackTrace: s);
      }
    }

    final dialog = PlatformInfos.isDesktop
        ? await _dialogFullScreenWeb(future: capture, context: twakeContext)
        : await _dialogFullScreenMobile(future: capture, context: twakeContext);
    final outcome = dialog.result;
    if (outcome == null) {
      return LoadingDialogResult<T>(
        error: dialog.error,
        stackTrace: dialog.stackTrace,
      );
    }
    final error = outcome.error;
    final errorContext = TwakeApp.routerKey.currentContext;
    if (error != null && errorContext != null && errorContext.mounted) {
      await showConfirmAlertDialog(
        context: errorContext,
        message: (error as Object).toLocalizedString(errorContext),
        okLabel: L10n.of(errorContext)!.close,
      );
    }
    return outcome;
  }

  static Future<LoadingDialogResult<T>> _dialogFullScreenWeb<T>({
    required Future<T> Function() future,
    required BuildContext context,
  }) async {
    return await showFutureLoadingDialog(
      context: context,
      future: future,
      loadingIcon: LottieBuilder.asset(
        Assets.twakeLoading.path,
        width: lottieSizeWeb,
        height: lottieSizeWeb,
      ),
      barrierColor: LinagoraSysColors.material().onPrimary.withOpacity(0.75),
      loadingTitle: L10n.of(context)!.loading,
      loadingTitleStyle: Theme.of(context).textTheme.titleLarge,
      maxWidth: maxWidthLoadingDialogWeb,
      errorTitle: L10n.of(context)!.errorDialogTitle,
    );
  }

  static Future<LoadingDialogResult<T>> _dialogFullScreenMobile<T>({
    required Future<T> Function() future,
    required BuildContext context,
  }) async {
    return await showFutureLoadingDialog(
      context: context,
      future: future,
      maxWidth: double.infinity,
      loadingIcon: LottieBuilder.asset(
        Assets.twakeLoading.path,
        width: lottieSizeMobile,
        height: lottieSizeMobile,
      ),
      barrierColor: LinagoraSysColors.material().onPrimary.withOpacity(0.75),
      loadingTitle: L10n.of(context)!.loading,
      loadingTitleStyle: Theme.of(context).textTheme.titleMedium,
      errorTitle: L10n.of(context)!.errorDialogTitle,
    );
  }

  /// Shows the dialog that runs [future]; its result is what the dialog is
  /// popped with (the failed login event when the account could not be
  /// stored).
  static Future<Object?> showStreamDialogFullScreen({
    required Future Function() future,
    Client? account,
  }) async {
    final twakeContext = TwakeApp.routerKey.currentContext;
    if (twakeContext == null) {
      Logs().e(
        'TwakeLoadingDialog()::showStreamDialogFullScreen - Twake context is null',
      );
    }
    return await showDialog<Object?>(
      context: twakeContext!,
      builder: (context) => InitClientDialog(future: future, account: account),
      barrierDismissible: false,
      barrierColor: Colors.transparent,
      useRootNavigator: false,
    );
  }

  static Future<bool?> showDialogFullScreen({
    required Widget Function() builder,
    bool barrierDismissible = true,
    Color? barrierColor,
    bool useSafeArea = false,
  }) {
    final twakeContext = TwakeApp.routerKey.currentContext;
    if (twakeContext == null) {
      Logs().e(
        'TwakeLoadingDialog()::showDialogFullScreen - Twake context is null',
      );
      return Future.value(null);
    }
    return showDialog(
      context: twakeContext,
      builder: (context) => builder(),
      barrierColor: barrierColor,
      barrierDismissible: barrierDismissible,
      useRootNavigator: false,
      useSafeArea: useSafeArea,
    );
  }
}

class ProgressDialog extends StatelessWidget {
  final double lottieSize;

  final ValueListenable<String?>? title;

  const ProgressDialog({super.key, required this.lottieSize, this.title});

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: Colors.transparent,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          LottieBuilder.asset(
            Assets.twakeLoading.path,
            width: lottieSize,
            height: lottieSize,
          ),
          const SizedBox(height: 24),
          if (title case final title?)
            ValueListenableBuilder<String?>(
              valueListenable: title,
              builder: (context, value, _) => _title(context, value),
            )
          else
            _title(context, null),
        ],
      ),
    );
  }

  Widget _title(BuildContext context, String? value) => Text(
    value ?? L10n.of(context)!.loading,
    style: PlatformInfos.isDesktop
        ? Theme.of(context).textTheme.titleLarge
        : Theme.of(context).textTheme.titleMedium,
    overflow: TextOverflow.ellipsis,
  );
}

enum ConfirmResult { ok, cancel }

Future<ConfirmResult> showConfirmAlertDialog({
  required BuildContext context,
  bool useRootNavigator = true,
  bool barrierDismissible = true,
  String? title,
  String? message,
  String? okLabel,
  String? cancelLabel,
  void Function()? onClose,
  Color? okLabelButtonColor,
  Color? cancelLabelButtonColor,
  Color? okTextColor,
  Color? cancelTextColor,
  bool showCloseButton = false,
  bool isArrangeActionButtonsVertical = false,
}) async {
  final result = await showModal<ConfirmResult>(
    context: context,
    configuration: FadeScaleTransitionConfiguration(
      barrierDismissible: barrierDismissible,
    ),
    useRootNavigator: useRootNavigator,
    builder: (context) {
      return ConfirmationDialogBuilder(
        key: TwakeDialog.showConfirmAlertDialogKey,
        title: title ?? '',
        textContent: message ?? '',
        confirmText: okLabel ?? '',
        cancelText: cancelLabel ?? '',
        confirmLabelButtonColor: okTextColor,
        cancelLabelButtonColor: cancelTextColor,
        confirmBackgroundButtonColor: okLabelButtonColor,
        cancelBackgroundButtonColor: cancelLabelButtonColor,
        isArrangeActionButtonsVertical: isArrangeActionButtonsVertical,
        onConfirmButtonAction: () {
          Navigator.of(context).pop(ConfirmResult.ok);
          onClose?.call();
        },
        onCancelButtonAction: () {
          Navigator.of(context).pop(ConfirmResult.cancel);
          onClose?.call();
        },
        // The builder draws the close icon whenever this callback is set.
        onCloseButtonAction: showCloseButton
            ? () {
                Navigator.of(context).pop(ConfirmResult.cancel);
                onClose?.call();
              }
            : null,
      );
    },
  );

  return result ?? ConfirmResult.cancel;
}
