import 'package:flutter/material.dart';
import 'package:linagora_design_flutter/colors/linagora_sys_colors.dart';
import 'package:linagora_design_flutter/style/linagora_text_style.dart';

class TwakeToastStyle {
  static Color get backgroundColor =>
      LinagoraSysColors.material().inverseSurface;

  static Color get foregroundColor =>
      LinagoraSysColors.material().onInverseSurface;

  static const Color actionColor = Color(0xFF9BC8FF);

  static const Color infoIconColor = Color(0xFF9BC8FF);

  static const Color successIconColor = Color(0xFF6DD58C);

  static const Color errorIconColor = Color(0xFFFF8A80);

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
    foregroundColor,
  );

  static TextStyle actionTextStyle(BuildContext context) =>
      _themed(context, LinagoraTextStyle.material().labelLarge, actionColor);

  // Keeps the app font family, which the token styles do not carry.
  static TextStyle _themed(BuildContext context, TextStyle token, Color color) {
    final base = Theme.of(context).textTheme.bodyMedium ?? const TextStyle();
    return base.merge(token).copyWith(color: color);
  }
}
