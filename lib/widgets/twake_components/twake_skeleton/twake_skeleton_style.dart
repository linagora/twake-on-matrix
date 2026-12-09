import 'package:flutter/material.dart';

class TwakeSkeletonStyle {
  static Color boneColor(BuildContext context) =>
      Theme.of(context).colorScheme.surfaceContainerHighest;

  static Color highlightColor(BuildContext context) =>
      Theme.of(context).colorScheme.surface;

  static const Duration period = Duration(milliseconds: 1500);

  static const double radius = 6;

  static const double lineHeight = 12;
}
