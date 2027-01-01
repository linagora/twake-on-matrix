import 'dart:math';

import 'package:flutter/widgets.dart';

class FilterPillsStyle {
  static const double pillHeight = 32;
  static const double pillMaxWidth = 240;
  static const double touchTargetHeight = 48;
  static const double height = touchTargetHeight;

  static double heightOf(BuildContext context) =>
      max(height, MediaQuery.textScalerOf(context).scale(height));
  static const double spacing = 8;
  static const double dotRadius = 4;
  static const double dotGap = 6;
  static const double checkSize = 16;
  static const double fadeWidth = 24;
  static const EdgeInsets padding = EdgeInsets.symmetric(horizontal: 16);
  static const EdgeInsets pillContentPadding = EdgeInsets.symmetric(
    horizontal: 14,
  );
}
