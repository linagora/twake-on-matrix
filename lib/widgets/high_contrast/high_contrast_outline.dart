import 'package:flutter/material.dart';

/// The line that high contrast draws over the edge of [child], for a
/// component that takes no [BorderSide] of its own.
class HighContrastOutline extends StatelessWidget {
  const HighContrastOutline({
    super.key,
    required this.side,
    required this.borderRadius,
    required this.child,
  });

  /// Usually [edgeOf] or [selectionOf].
  final BorderSide side;
  final BorderRadius borderRadius;
  final Widget child;

  /// The edge of a control or of a surface. None out of high contrast.
  static BorderSide edgeOf(BuildContext context) =>
      MediaQuery.highContrastOf(context)
      ? BorderSide(color: Theme.of(context).colorScheme.outline)
      : BorderSide.none;

  /// The mark of the selected one among its neighbours, so that a colour is
  /// not the only cue. None out of high contrast.
  static BorderSide selectionOf(
    BuildContext context, {
    required bool isSelected,
  }) => isSelected && MediaQuery.highContrastOf(context)
      ? selection(Theme.of(context).colorScheme)
      : BorderSide.none;

  static BorderSide selection(ColorScheme scheme) =>
      BorderSide(color: scheme.primary, width: 2);

  @override
  Widget build(BuildContext context) => DecoratedBox(
    position: DecorationPosition.foreground,
    decoration: ShapeDecoration(
      shape: RoundedRectangleBorder(borderRadius: borderRadius, side: side),
    ),
    child: child,
  );
}
