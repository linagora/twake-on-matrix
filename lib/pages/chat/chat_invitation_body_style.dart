import 'package:twake_chat/di/global/get_it_initializer.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';
import 'package:flutter/material.dart';

class ChatInvitationBodyStyle {
  static final ResponsiveUtils responsiveUtils = getIt.get<ResponsiveUtils>();

  static Color backgroundColor(BuildContext context) =>
      Theme.of(context).colorScheme.surfaceContainerLowest.withOpacity(0.5);

  static const double _mobileIconSize = 140;
  static const double _nonMobileIconSize = 180;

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

  // Dialog Parent
  static const double dialogBorderRadius = 16.0;
  static const double dialogPadding = 16.0;

  // Dialog Buttons
  static const double dialogButtonSpacing = 8.0;
  static const double dialogButtonBorderRadius = 100.0;
  static const double dialogButtonHeight = 48.0;

  // Chat Invitation Bottom Bar
  static const double chatInvitationBottomBarPadding = 16.0;
  static const double chatInvitationBottomBarHeight = 96.0;
  static const double chatInvitationBottomBarIconSize = 24.0;
  static const double chatInvitationBottomBarIconSpacing = 8.0;

  static const double _mobileMaxWidth = 330;
  static const double _nonMobileMaxWidth = 442;

  static double maxWidth(BuildContext context) {
    if (responsiveUtils.isMobile(context)) {
      return _mobileMaxWidth;
    } else {
      return _nonMobileMaxWidth;
    }
  }
}
