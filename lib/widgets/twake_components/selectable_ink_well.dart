import 'package:flutter/material.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:twake_chat/widgets/high_contrast/high_contrast_outline.dart';

/// The [TwakeInkWell] of a row that can be the selected one of its list: its
/// fill is the only cue of it, so high contrast adds an outline.
class SelectableInkWell extends StatelessWidget {
  const SelectableInkWell({
    super.key,
    required this.isSelected,
    required this.child,
    this.onTap,
    this.onSecondaryTapDown,
    this.onLongPress,
  });

  final bool isSelected;
  final Widget child;
  final VoidCallback? onTap;
  final GestureTapDownCallback? onSecondaryTapDown;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) => HighContrastOutline(
    side: HighContrastOutline.selectionOf(context, isSelected: isSelected),
    borderRadius: LinagoraHoverStyle.of(context).hoverBorderRadius,
    child: TwakeInkWell(
      isSelected: isSelected,
      onTap: onTap,
      onSecondaryTapDown: onSecondaryTapDown,
      onLongPress: onLongPress,
      child: child,
    ),
  );
}
