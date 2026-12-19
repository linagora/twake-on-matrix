import 'dart:math';

import 'package:flutter/material.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';

class SharedChatsSectionStyle {
  const SharedChatsSectionStyle();

  static const double topSpacing = 8;
  static const double headingHeight = 40;
  static const double rowHeight = 56;
  static const double avatarSize = 40;
  static const double avatarFontSize = 16;
  static const double avatarSpacing = 12;
  static const double cardVerticalPadding = 4;

  static const EdgeInsets headingPadding = EdgeInsets.symmetric(horizontal: 12);
  static const EdgeInsets rowPadding = EdgeInsets.symmetric(horizontal: 12);

  static final BorderRadius cardBorderRadius = BorderRadius.circular(16);

  TextStyle? headingTextStyle(BuildContext context) => Theme.of(context)
      .textTheme
      .titleSmall
      ?.copyWith(color: LinagoraRefColors.material().neutral[40]);

  TextStyle? nameTextStyle(BuildContext context) => Theme.of(context)
      .textTheme
      .bodyLarge
      ?.copyWith(color: LinagoraSysColors.material().onSurface);

  double headingHeightOf(BuildContext context) =>
      max(headingHeight, _lineHeight(context, headingTextStyle(context)));

  double rowHeightOf(BuildContext context) =>
      max(rowHeight, _lineHeight(context, nameTextStyle(context)));

  double heightFor(BuildContext context, int count) => count == 0
      ? 0
      : topSpacing +
            headingHeightOf(context) +
            cardVerticalPadding * 2 +
            rowHeightOf(context) * count;

  double _lineHeight(BuildContext context, TextStyle? style) {
    final painter = TextPainter(
      text: TextSpan(text: '', style: style),
      textScaler: MediaQuery.textScalerOf(context),
      textDirection: Directionality.of(context),
      maxLines: 1,
    );
    final height = painter.preferredLineHeight;
    painter.dispose();
    return height;
  }
}
