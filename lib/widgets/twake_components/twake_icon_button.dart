import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

typedef OnTapIconButtonCallbackAction = void Function();
typedef OnTapDownIconButtonCallbackAction = void Function(TapDownDetails);

enum TwakeTapTargetSize { padded, shrinkWrap }

class TwakeIconButton extends StatefulWidget {
  final BoxDecoration? buttonDecoration;

  final IconData? icon;

  final String? imagePath;

  final double? imageSize;

  final String? tooltip;

  final EdgeInsets margin;

  final double? paddingAll;

  final EdgeInsetsGeometry? padding;

  final double? size;

  final double? fill;

  final double? weight;

  final OnTapIconButtonCallbackAction? onTap;

  final OnTapDownIconButtonCallbackAction? onTapDown;

  final bool? preferBelow;

  final Color? hoverColor;

  final Color? iconColor;

  final Color? highlightColor;

  final Color? splashColor;

  final TooltipTriggerMode? tooltipTriggerMode;

  final void Function()? onLongPress;

  final TwakeTapTargetSize tapTargetSize;

  const TwakeIconButton({
    super.key,
    this.tooltip,
    this.onTap,
    this.icon,
    this.imagePath,
    this.imageSize,
    this.paddingAll,
    this.padding,
    this.size,
    this.fill,
    this.weight,
    this.preferBelow,
    this.hoverColor,
    this.onTapDown,
    this.margin = const EdgeInsets.all(0),
    this.buttonDecoration,
    this.iconColor,
    this.highlightColor,
    this.splashColor,
    this.tooltipTriggerMode,
    this.onLongPress,
    this.tapTargetSize = TwakeTapTargetSize.padded,
  });

  @override
  State<TwakeIconButton> createState() => _TwakeIconButtonState();
}

class _TwakeIconButtonState extends State<TwakeIconButton> {
  // InkWell reports the finger on pointer down; the menu must open on activation.
  TapDownDetails? _lastDown;

  void _activate() {
    widget.onTap?.call();
    final onTapDown = widget.onTapDown;
    if (onTapDown == null) return;
    final box = context.findRenderObject()! as RenderBox;
    onTapDown(
      _lastDown ??
          TapDownDetails(
            globalPosition: box.localToGlobal(box.size.center(Offset.zero)),
          ),
    );
    _lastDown = null;
  }

  @override
  Widget build(BuildContext context) {
    final w = widget;
    final iconWidget = w.icon != null
        ? Icon(
            w.icon,
            size: w.size,
            fill: w.fill,
            weight: w.weight,
            color: w.iconColor,
          )
        : w.imagePath != null
        ? SvgPicture.asset(
            w.imagePath!,
            height: w.imageSize,
            width: w.imageSize,
            colorFilter: w.iconColor != null
                ? ColorFilter.mode(w.iconColor!, BlendMode.srcIn)
                : null,
          )
        : null;
    final padding = Padding(
      padding: w.padding ?? EdgeInsets.all(w.paddingAll ?? 8.0),
      child: iconWidget,
    );
    final content = w.tooltip != null
        ? Tooltip(
            key: ValueKey(
              'TwakeIconButtonTooltip_${w.tooltip}_${w.icon ?? w.imagePath}',
            ),
            showDuration: const Duration(seconds: 1),
            waitDuration: const Duration(seconds: 1),
            preferBelow: w.preferBelow,
            message: w.tooltip!,
            triggerMode: w.tooltipTriggerMode,
            // The Semantics label above already names the button.
            excludeFromSemantics: true,
            child: padding,
          )
        : padding;
    final enabled = w.onTap != null || w.onTapDown != null;

    return Material(
      color: Colors.transparent,
      child: Container(
        padding: w.margin,
        decoration:
            w.buttonDecoration ?? const BoxDecoration(shape: BoxShape.circle),
        child: Semantics(
          button: true,
          label: w.tooltip,
          enabled: enabled,
          child: InkWell(
            mouseCursor: SystemMouseCursors.click,
            onTap: enabled ? _activate : null,
            onTapDown: w.onTapDown != null ? (d) => _lastDown = d : null,
            onTapCancel: () => _lastDown = null,
            onLongPress: w.onLongPress,
            customBorder: const CircleBorder(),
            radius: w.paddingAll,
            hoverColor: w.hoverColor,
            highlightColor: w.highlightColor,
            splashColor: w.splashColor,
            child: w.tapTargetSize == TwakeTapTargetSize.padded
                ? ConstrainedBox(
                    constraints: const BoxConstraints(
                      minWidth: 48,
                      minHeight: 48,
                    ),
                    child: Center(
                      widthFactor: 1,
                      heightFactor: 1,
                      child: content,
                    ),
                  )
                : content,
          ),
        ),
      ),
    );
  }
}
