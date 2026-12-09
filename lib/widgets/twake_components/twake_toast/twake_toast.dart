import 'package:flutter/material.dart';
import 'package:twake_chat/widgets/twake_components/twake_toast/twake_toast_style.dart';

enum TwakeToastKind { info, success, error }

/// The button of a [TwakeToast], such as "Retry" or "Undo".
@immutable
class TwakeToastAction {
  final String label;
  final VoidCallback onPressed;

  const TwakeToastAction({required this.label, required this.onPressed});
}

/// A short notice at the bottom of the screen: one dark surface, an icon
/// coloured by [kind], an optional action and close button.
///
/// An error that offers an action stays until it is closed; every other toast
/// closes after [TwakeToastStyle.autoCloseDuration]. Info and success toasts
/// cut the message at [TwakeToastStyle.messageMaxLines]; the others show all
/// of it.
class TwakeToast extends StatelessWidget {
  static const Key actionKey = ValueKey('twake_toast_action');
  static const Key closeKey = ValueKey('twake_toast_close');

  final String message;

  /// Null shows no icon.
  final TwakeToastKind? kind;
  final TwakeToastAction? action;

  /// Null hides the close button.
  final VoidCallback? onClose;
  final String? closeTooltip;

  const TwakeToast({
    super.key,
    required this.message,
    this.kind,
    this.action,
    this.onClose,
    this.closeTooltip,
  });

  bool get isPersistent => kind == TwakeToastKind.error && action != null;

  @override
  Widget build(BuildContext context) {
    final kind = this.kind;
    final action = this.action;
    final onClose = this.onClose;
    final cutsMessage =
        kind == TwakeToastKind.info || kind == TwakeToastKind.success;

    return Semantics(
      liveRegion: true,
      container: true,
      child: Container(
        constraints: const BoxConstraints(minHeight: TwakeToastStyle.minHeight),
        padding: TwakeToastStyle.padding,
        decoration: BoxDecoration(
          color: TwakeToastStyle.backgroundColor(context),
          borderRadius: BorderRadius.circular(TwakeToastStyle.radius),
          boxShadow: TwakeToastStyle.shadows,
        ),
        child: Row(
          children: [
            if (kind != null) ...[
              ExcludeSemantics(
                child: Icon(
                  _iconOf(kind),
                  size: TwakeToastStyle.iconSize,
                  color: _colorOf(context, kind),
                ),
              ),
              const SizedBox(width: TwakeToastStyle.iconGap),
            ],
            Expanded(
              child: Padding(
                padding: TwakeToastStyle.messagePadding,
                child: Text(
                  message,
                  maxLines: cutsMessage
                      ? TwakeToastStyle.messageMaxLines
                      : null,
                  overflow: cutsMessage ? TextOverflow.ellipsis : null,
                  style: TwakeToastStyle.messageTextStyle(context),
                ),
              ),
            ),
            if (action != null)
              ConstrainedBox(
                constraints: const BoxConstraints(
                  maxWidth: TwakeToastStyle.actionMaxWidth,
                ),
                child: TextButton(
                  key: actionKey,
                  onPressed: action.onPressed,
                  style: TextButton.styleFrom(
                    foregroundColor: TwakeToastStyle.actionColor(context),
                    textStyle: TwakeToastStyle.actionTextStyle(context),
                    minimumSize: const Size.square(48),
                  ),
                  child: Text(
                    action.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
            if (onClose != null)
              IconButton(
                key: closeKey,
                onPressed: onClose,
                tooltip: closeTooltip,
                iconSize: TwakeToastStyle.closeIconSize,
                color: TwakeToastStyle.foregroundColor(context),
                icon: const Icon(Icons.close),
              )
            else
              const SizedBox(width: TwakeToastStyle.endGapWithoutClose),
          ],
        ),
      ),
    );
  }

  static IconData _iconOf(TwakeToastKind kind) => switch (kind) {
    TwakeToastKind.info => Icons.info,
    TwakeToastKind.success => Icons.check_circle,
    TwakeToastKind.error => Icons.error,
  };

  static Color _colorOf(BuildContext context, TwakeToastKind kind) =>
      switch (kind) {
        TwakeToastKind.info => TwakeToastStyle.infoIconColor(context),
        TwakeToastKind.success => TwakeToastStyle.successIconColor(context),
        TwakeToastKind.error => TwakeToastStyle.errorIconColor(context),
      };
}
