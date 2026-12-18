import 'package:flutter/widgets.dart';

class FilterPillsStyle {
  static const double pillHeight = 32;
  static const double pillMaxWidth = 240;
  static const double touchTargetHeight = 48;
  static const double height = touchTargetHeight;

  /// The row grows with the text so that a pill keeps its label in full.
  static double heightOf(BuildContext context) =>
      MediaQuery.textScalerOf(context).scale(height);
  static const double spacing = 8;
  static const double dotRadius = 4;
  static const double dotGap = 6;
  static const double fadeWidth = 24;
  static const EdgeInsets padding = EdgeInsets.symmetric(horizontal: 16);
  static const EdgeInsets pillContentPadding = EdgeInsets.symmetric(
    horizontal: 14,
  );
}
