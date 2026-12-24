import 'package:flutter/material.dart';

class ChatProfileInfoStyle {
  static Color presenceRingColor(BuildContext context) =>
      Theme.of(context).colorScheme.surface;

  static const double iconPadding = 8;
  static const double iconSize = 24;
  static const double copyIconSize = 20;

  static const double textSpacing = 4;

  static const double avatarFontSize = 36;
  static const double avatarHeight = 304;

  static const double toolbarHeightSliverAppBar = 224.0;

  static const double maxAvatarHeight = 304.0;

  static BorderRadius copiableContainerBorderRadius = BorderRadius.circular(16);

  static const EdgeInsetsGeometry mainPadding = EdgeInsets.symmetric(
    horizontal: 12,
    vertical: 12,
  );

  static const EdgeInsetsGeometry backIconPadding = EdgeInsets.symmetric(
    vertical: 8,
    horizontal: 4,
  );

  static const EdgeInsetsGeometry copiableContainerPadding = EdgeInsets.all(
    12.0,
  );

  static const EdgeInsetsGeometry copiableContainerMargin =
      EdgeInsets.symmetric(vertical: 12);

  static const EdgeInsetsGeometry textPadding = EdgeInsets.symmetric(
    horizontal: 8,
  );

  static const EdgeInsetsGeometry titleSharedMediaAndFilesPadding =
      EdgeInsets.only(top: 30);

  static Decoration tabViewDecoration(BuildContext context) => BoxDecoration(
    color: Theme.of(context).colorScheme.surfaceContainerLowest,
  );
}
