import 'package:flutter/material.dart';

class SearchViewStyle {
  static double get toolbarHeightSearch => 56.0;

  static double get toolbarHeightOfSliverAppBar => 44.0;

  static EdgeInsetsGeometry get paddingRecentChatsHeaders =>
      const EdgeInsets.symmetric(horizontal: 16);

  static EdgeInsetsGeometry get paddingLeadingAppBar =>
      const EdgeInsetsDirectional.only(end: 8, start: 8);

  static EdgeInsetsGeometry get paddingRecentChats => const EdgeInsets.all(8);

  static const double paddingBackButton = 8.0;

  static TextStyle? headerTextStyle(BuildContext context) => Theme.of(context)
      .textTheme
      .labelLarge
      ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant);
}
