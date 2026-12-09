import 'package:twake_chat/config/themes.dart';
import 'package:twake_chat/di/global/get_it_initializer.dart';
import 'package:twake_chat/generated/assets.gen.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';
import 'package:flutter/material.dart';
import 'package:linagora_design_flutter/spacings/linagora_spacing.dart';

class ChatViewBodyStyle {
  static ResponsiveUtils responsive = getIt.get<ResponsiveUtils>();

  static double bottomSheetPadding(BuildContext context) =>
      TwakeThemes.isColumnMode(context) ? 16.0 : 8.0;

  static double chatScreenMaxWidth = 800.0;

  static double dividerSize = 1.0;

  /// Minimum gap between the last message (or its reactions) and the composer bar.
  static const double eventListBottomSpacing = LinagoraSpacing.base * 0.5;

  static double blockedUserBannerHeight = 40.0;

  static const double dragOverlayOpacity = 0.9;

  static const Color backgroundColor = Color(0xFFF4EFE8);

  /// Under the wallpaper while it loads (React `wallpaper.ts`).
  static Color backgroundColorOf(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
      ? const Color(0xFF2C3448)
      : const Color(0xFFDEE4FC);

  static String imageBackground(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
      ? Assets.images.chatBgDark.path
      : Assets.images.chatBgLight.path;

  static EdgeInsets inputBarPadding(BuildContext context) =>
      EdgeInsets.symmetric(
        horizontal: responsive.isMobile(context) ? 8.0 : 16.0,
      );
}
