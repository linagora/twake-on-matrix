import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:twake_chat/generated/assets.gen.dart';
import 'package:twake_chat/widgets/avatar/avatar_style.dart';

class GhostAvatar extends StatelessWidget {
  const GhostAvatar({
    super.key,
    this.size = AvatarStyle.defaultSize,
    this.onTap,
  });

  static const double _iconRatio = 0.6;

  final double size;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final iconSize = size * _iconRatio;
    return InkWell(
      onTap: onTap,
      customBorder: const CircleBorder(),
      child: Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: colorScheme.surfaceContainerHighest,
          shape: BoxShape.circle,
        ),
        child: SvgPicture.asset(
          Assets.images.icGhost.path,
          width: iconSize,
          height: iconSize,
          colorFilter: ColorFilter.mode(
            colorScheme.onSurfaceVariant,
            BlendMode.srcIn,
          ),
        ),
      ),
    );
  }
}
