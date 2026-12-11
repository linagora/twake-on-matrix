import 'package:twake_chat/utils/extension/build_context_extension.dart';
import 'package:flutter/material.dart';

class TwakeContextMenuStyle {
  static Color? defaultMenuColor(BuildContext context) {
    return Theme.of(context).colorScheme.surfaceContainerLowest;
  }

  static Color? defaultItemColorIcon(BuildContext context) {
    return Theme.of(context).colorScheme.onSurface;
  }

  static const double defaultVerticalPadding = 0.0;
  static const double menuElevation = 2.0;
  static const double menuBorderRadius = 20.0;
  static const double menuMinWidth = 196.0;
  static const double menuMaxWidth = 306.0;
  static const double menuScreenMargin = 8.0;
  static const double defaultItemIconSize = 24.0;
  static const EdgeInsets defaultItemPadding = EdgeInsets.symmetric(
    vertical: 11.0,
    horizontal: 16.0,
  );
  static const double defaultItemElementsGap = 12.0;

  static TextStyle? defaultItemTextStyle(BuildContext context) {
    return context.textTheme.bodyMedium!.copyWith(
      color: Theme.of(context).colorScheme.onSurface,
    );
  }
}
