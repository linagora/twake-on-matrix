import 'package:flutter/material.dart';
import 'package:linagora_design_flutter/colors/linagora_sys_colors.dart';
import 'package:twake_chat/widgets/avatar/avatar_style.dart';

class SavedMessagesAvatar extends StatelessWidget {
  const SavedMessagesAvatar({
    super.key,
    this.size = AvatarStyle.defaultSize,
    this.onTap,
  });

  final double size;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = LinagoraSysColors.material();
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: colors.primary,
          shape: BoxShape.circle,
        ),
        child: Icon(
          Icons.bookmark_outline,
          size: size / 2,
          color: colors.onPrimary,
        ),
      ),
    );
  }
}
