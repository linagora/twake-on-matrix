import 'package:flutter/material.dart';

class AvatarStyle {
  static const double defaultSize = 56.0;
  static const double defaultFontSize = 24.0;
  static const defaultBorderRadius = BorderRadius.all(Radius.circular(28.0));

  static Color? defaultTextColor(BuildContext context, bool noPic) {
    return noPic ? initialsColor(context) : null;
  }

  /// White hardly shows on the light gradients of the avatars; in high contrast
  /// the initials are black, which reads at 4.5:1 on all of them.
  static Color initialsColor(BuildContext context) =>
      MediaQuery.highContrastOf(context)
      ? Theme.of(context).colorScheme.scrim
      : Colors.white;

  static const String fontFamily = 'SFProRounded';
  static const FontWeight fontWeight = FontWeight.w700;

  static BorderRadius borderRadius(double? size) {
    return BorderRadius.circular((size ?? 56) / 2);
  }

  static BoxBorder defaultBorder = Border.all(color: Colors.transparent);
}
