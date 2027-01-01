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
  static var _latestLeft = Completer<void>();
  static ScaffoldMessengerState? _latestMessenger;

  static Future<void> whenNoneLeft() async {
    final latest = _latest;
    if (latest == null) return;
    await Future.any([latest.closed, _latestLeft.future]);
    if (!identical(latest, _latest)) await whenNoneLeft();
  }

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
        _leaveLatest();
      }
    });
  }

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
    _leaveLatest();
    _latestLeft = Completer<void>();
    _latestMessenger = messenger;
    return _latest = messenger.showSnackBar(
      SnackBar(
        width: TwakeSnackBarStyle.widthSnackBar(context),
        padding: EdgeInsets.zero,
        backgroundColor: Colors.transparent,
        elevation: 0,
        duration: duration ?? TwakeToastStyle.autoCloseDuration,
        persist: duration == null && toast.isPersistent,
        content: _DisposeNotifier(
          onDisposed: () => _onToastDisposed(messenger),
          child: toast,
        ),
      ),
    );
  }

  static void _onToastDisposed(ScaffoldMessengerState messenger) {
    scheduleMicrotask(() {
      if (!messenger.mounted && identical(messenger, _latestMessenger)) {
        _leaveLatest();
      }
    });
  }

  static void _leaveLatest() {
    if (!_latestLeft.isCompleted) _latestLeft.complete();
  }
}

class _DisposeNotifier extends StatefulWidget {
  const _DisposeNotifier({required this.onDisposed, required this.child});

  final VoidCallback onDisposed;
  final Widget child;

  @override
  State<_DisposeNotifier> createState() => _DisposeNotifierState();
}

class _DisposeNotifierState extends State<_DisposeNotifier> {
  @override
  void dispose() {
    widget.onDisposed();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
