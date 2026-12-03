import 'package:twake_chat/config/app_config.dart';
import 'package:twake_chat/di/global/get_it_initializer.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';
import 'package:flutter/material.dart';
import 'package:linagora_design_flutter/style/linagora_text_theme.dart';

class TwakeAppBarStyle {
  static ResponsiveUtils responsiveUtils = getIt.get<ResponsiveUtils>();

  bool isMobile(BuildContext context) => responsiveUtils.isMobile(context);

  static const double phoneToolbarHeight = 56;

  static double toolbarHeight(BuildContext context) =>
      responsiveUtils.isMobile(context)
      ? phoneToolbarHeight
      : AppConfig.toolbarHeight(context);

  static TextStyle? titleTextStyle(
    BuildContext context, {
    bool isDialog = false,
  }) => isDialog
      ? Theme.of(context).textTheme.headlineSmall?.copyWith(
          color: Theme.of(context).colorScheme.onSurface,
          height: 32 / 24,
        )
      : responsiveUtils.isMobile(context)
      ? (Theme.of(context).extension<LinagoraTextThemeExtension>() ??
                LinagoraTextThemeExtension.material())
            .bodyLarge1
            .copyWith(
              color: Theme.of(context).colorScheme.onSurface,
              height: 24 / 17,
            )
      : Theme.of(context).textTheme.titleLarge?.copyWith(
          color: Theme.of(context).colorScheme.onSurface,
          height: 28 / 22,
        );

  static const double titleTrailingSpacing = 8;

  static const double capsuleSize = 40;
  static const double capsuleIconSize = 18;
  static const double capsuleEnd = 16;
  static const double capsuleSpacing = 8;
  static const double capsuleBottom = (phoneToolbarHeight - capsuleSize) / 2;

  static const double dividerHeight = 1.0;
  static const double dividerthickness = 1.0;
  static const EdgeInsets leadingIconPadding = EdgeInsets.only(left: 12);
  static const double leadingIconSize = 24;

  static const EdgeInsetsGeometry backIconPadding = EdgeInsets.symmetric(
    vertical: 8,
    horizontal: 4,
  );
}
