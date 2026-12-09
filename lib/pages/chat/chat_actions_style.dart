import 'package:flutter/material.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';

class ChatActionsStyle {
  /// A status colour at 12 % over the paper, as React tints its chips.
  static Color tint(BuildContext context, Color color) => Color.alphaBlend(
    color.withValues(alpha: 0.12),
    Theme.of(context).colorScheme.surfaceContainerLowest,
  );

  static Color colorBackgroundGalleryBottom(BuildContext context) =>
      Colors.transparent;

  static Color colorBackgroundDocumentBottom(BuildContext context) =>
      tint(context, TwakeUiColors.of(context).warning.main);

  static Color colorBackgroundLocationBottom(BuildContext context) =>
      tint(context, TwakeUiColors.of(context).info.main);

  static Color colorBackgroundContactBottom(BuildContext context) =>
      tint(context, TwakeUiColors.of(context).error.main);

  static Color colorGalleryIcon(BuildContext context) =>
      Theme.of(context).colorScheme.primary;

  static Color colorDocumentIcon(BuildContext context) =>
      TwakeUiColors.of(context).warning.main;

  static Color colorLocationIcon(BuildContext context) =>
      TwakeUiColors.of(context).info.main;

  static Color colorContactIcon(BuildContext context) =>
      TwakeUiColors.of(context).error.main;
}
