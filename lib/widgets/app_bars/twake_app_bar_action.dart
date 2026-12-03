import 'package:flutter/material.dart';
import 'package:linagora_design_flutter/colors/linagora_state_layer.dart';
import 'package:linagora_design_flutter/colors/linagora_sys_colors.dart';
import 'package:twake_chat/widgets/app_bars/twake_app_bar_style.dart';
import 'package:twake_chat/widgets/twake_components/floating_capsule.dart';

/// An icon action of a phone header, in a floating capsule. Goes in
/// `TwakeAppBar.capsuleActions`.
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
    final onSurface = LinagoraSysColors.material().onSurface;
    return SizedBox.square(
      dimension: TwakeAppBarStyle.capsuleSize,
      child: FloatingCapsule(
        child: IconButton(
          tooltip: tooltip,
          iconSize: TwakeAppBarStyle.capsuleIconSize,
          color: onSurface,
          disabledColor: onSurface.withValues(
            alpha: LinagoraStateLayer.disabledContentOpacity,
          ),
          icon: Icon(icon),
          onPressed: onPressed,
        ),
      ),
    );
  }
}
