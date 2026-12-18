import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_svg/flutter_svg.dart';

typedef OnTapIconButtonCallbackAction = void Function();
typedef OnTapDownIconButtonCallbackAction = void Function(TapDownDetails);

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
    final enabled = w.onTap != null || w.onTapDown != null;

    return Material(
      color: Colors.transparent,
      child: Container(
        padding: w.margin,
        decoration:
            w.buttonDecoration ?? const BoxDecoration(shape: BoxShape.circle),
        child: _MinTapTarget(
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
            child: w.tooltip != null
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
                : padding,
          ),
        ),
      ),
    );
  }
}

/// A button node whose touch and semantics area is at least 48x48 while its
/// layout keeps the size of the child, so compact bars do not grow.
class _MinTapTarget extends SingleChildRenderObjectWidget {
  final bool button;
  final String? label;
  final bool enabled;

  const _MinTapTarget({
    required this.button,
    required this.label,
    required this.enabled,
    required super.child,
  });

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderMinTapTarget(
    button: button,
    label: label,
    enabled: enabled,
    textDirection: Directionality.of(context),
  );

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderMinTapTarget renderObject,
  ) {
    renderObject
      ..button = button
      ..label = label
      ..enabled = enabled
      ..textDirection = Directionality.of(context);
  }
}

class _RenderMinTapTarget extends RenderProxyBox {
  static const double _min = 48;

  _RenderMinTapTarget({
    required bool button,
    required String? label,
    required bool enabled,
    required this.textDirection,
  }) : _button = button,
       _label = label,
       _enabled = enabled;

  TextDirection textDirection;

  bool _button;
  bool get button => _button;

  set button(bool v) {
    if (_button == v) return;
    _button = v;
    markNeedsSemanticsUpdate();
  }

  String? _label;
  String? get label => _label;

  set label(String? v) {
    if (_label == v) return;
    _label = v;
    markNeedsSemanticsUpdate();
  }

  bool _enabled;
  bool get enabled => _enabled;

  set enabled(bool v) {
    if (_enabled == v) return;
    _enabled = v;
    markNeedsSemanticsUpdate();
  }

  @override
  Rect get semanticBounds => Rect.fromCenter(
    center: size.center(Offset.zero),
    width: math.max(size.width, _min),
    height: math.max(size.height, _min),
  );

  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) {
    if (super.hitTest(result, position: position)) return true;
    if (!semanticBounds.contains(position)) return false;
    final center = size.center(Offset.zero);
    return result.addWithRawTransform(
      transform: MatrixUtils.forceToPoint(center),
      position: center,
      hitTest: (result, position) =>
          child?.hitTest(result, position: position) ?? false,
    );
  }

  @override
  void describeSemanticsConfiguration(SemanticsConfiguration config) {
    super.describeSemanticsConfiguration(config);
    config
      ..isSemanticBoundary = false
      ..isButton = _button
      ..label = _label ?? ''
      ..isEnabled = _enabled
      ..textDirection = textDirection;
  }
}
