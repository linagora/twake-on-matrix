import 'package:flutter/material.dart';
import 'package:linagora_design_flutter/colors/linagora_sys_colors.dart';
import 'package:twake_chat/widgets/app_bars/twake_app_bar_style.dart';
import 'package:twake_chat/widgets/twake_components/floating_capsule.dart';

/// An icon action of a header: in a floating capsule on a phone, a bare icon
/// on a wide screen. Goes in `TwakeAppBar.capsuleActions`.
class TwakeAppBarAction extends StatelessWidget {
  const TwakeAppBarAction({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  });

  final IconData icon;
  final String tooltip;

  /// Null greys the icon out.
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final isMobile = TwakeAppBarStyle.responsiveUtils.isMobile(context);
    final button = IconButton(
      tooltip: tooltip,
      iconSize: isMobile ? TwakeAppBarStyle.capsuleIconSize : null,
      color: isMobile ? LinagoraSysColors.material().onSurface : null,
      icon: Icon(icon),
      onPressed: onPressed,
    );
    if (!isMobile) return button;
    return SizedBox.square(
      dimension: TwakeAppBarStyle.capsuleSize,
      child: FloatingCapsule(child: button),
    );
  }
}
