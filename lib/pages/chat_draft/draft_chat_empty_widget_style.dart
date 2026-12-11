import 'package:twake_chat/di/global/get_it_initializer.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';
import 'package:flutter/material.dart';

class DraftChatEmptyWidgetStyle {
  static final ResponsiveUtils responsiveUtils = getIt.get<ResponsiveUtils>();

  static Color greetingButtonBackground(BuildContext context) =>
      Theme.of(context).colorScheme.surfaceContainerLowest.withOpacity(0.5);

  static const double _mobileIconSize = 140;
  static const double _nonMobileIconSize = 180;
  static const double _mobileMaxWidth = 330;
  static const double _nonMobileMaxWidth = 442;

  static double iconSize(BuildContext context) {
    if (responsiveUtils.isMobile(context)) {
      return _mobileIconSize;
    } else {
      return _nonMobileIconSize;
    }
  }

  static TextStyle? titleStyle(BuildContext context) {
    if (responsiveUtils.isMobile(context)) {
      return Theme.of(context).textTheme.headlineSmall?.copyWith(
        color: Theme.of(context).colorScheme.onSurface,
      );
    } else {
      return Theme.of(context).textTheme.headlineLarge?.copyWith(
        color: Theme.of(context).colorScheme.onSurface,
      );
    }
  }

  static TextStyle? subTitleStyle(BuildContext context) {
    if (responsiveUtils.isMobile(context)) {
      return Theme.of(context).textTheme.labelLarge?.copyWith(
        color: Theme.of(context).colorScheme.onSurfaceVariant,
      );
    } else {
      return Theme.of(context).textTheme.bodyLarge?.copyWith(
        color: Theme.of(context).colorScheme.onSurfaceVariant,
      );
    }
  }

  static double maxWidth(BuildContext context) {
    if (responsiveUtils.isMobile(context)) {
      return _mobileMaxWidth;
    } else {
      return _nonMobileMaxWidth;
    }
  }
}
