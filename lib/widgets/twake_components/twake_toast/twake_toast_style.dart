import 'package:flutter/material.dart';
import 'package:linagora_design_flutter/twake_ui/twake_ui_colors.dart';
import 'package:linagora_design_flutter/style/linagora_text_style.dart';

class TwakeToastStyle {
  static Color backgroundColor(BuildContext context) =>
      Theme.of(context).colorScheme.inverseSurface;

  static Color foregroundColor(BuildContext context) =>
      Theme.of(context).colorScheme.onInverseSurface;

  static Color actionColor(BuildContext context) =>
      Theme.of(context).colorScheme.inversePrimary;

  // The toast is dark in a light theme and light in a dark one, so its status
  // icons come from the opposite palette.
  static TwakeUiColors _oppositeColors(BuildContext context) =>
      Theme.of(context).brightness == Brightness.light
      ? TwakeUiColors.dark
      : TwakeUiColors.light;

  static Color infoIconColor(BuildContext context) =>
      _oppositeColors(context).info.main;

  static Color successIconColor(BuildContext context) =>
      _oppositeColors(context).success.main;

  static Color errorIconColor(BuildContext context) =>
      _oppositeColors(context).error.main;

  static const double radius = 12;

  static const double minHeight = 48;

  static const EdgeInsetsDirectional padding = EdgeInsetsDirectional.only(
    start: 16,
    end: 4,
  );

  static const EdgeInsets messagePadding = EdgeInsets.symmetric(vertical: 12);

  static const double iconSize = 20;

  static const double iconGap = 12;

  static const double closeIconSize = 20;

  // Leaves the message at least half of a 334 wide toast.
  static const double actionMaxWidth = 120;

  static const double endGapWithoutClose = 12;

  static const int messageMaxLines = 2;

  static const Duration autoCloseDuration = Duration(seconds: 6);

  static const List<BoxShadow> shadows = [
    BoxShadow(color: Color(0x33000000), blurRadius: 12, offset: Offset(0, 4)),
  ];

  static TextStyle messageTextStyle(BuildContext context) => _themed(
    context,
    LinagoraTextStyle.material().bodyMedium3,
    foregroundColor(context),
  );

  static TextStyle actionTextStyle(BuildContext context) => _themed(
    context,
    LinagoraTextStyle.material().labelLarge,
    actionColor(context),
  );

  // Keeps the app font family, which the token styles do not carry.
  static TextStyle _themed(BuildContext context, TextStyle token, Color color) {
    final base = Theme.of(context).textTheme.bodyMedium ?? const TextStyle();
    return base.merge(token).copyWith(color: color);
  }
}
