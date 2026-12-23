import 'package:twake_chat/pages/profile_info/copiable_profile_row/copiable_profile_row.dart';
import 'package:twake_chat/pages/chat_profile_info/chat_profile_info_style.dart';
import 'package:flutter/material.dart';

import 'package:flutter_svg/flutter_svg.dart';

class SvgCopiableProfileRow extends StatelessWidget {
  final String leadingIconPath;
  final String caption;
  final String copiableText;
  final bool enableDividerTop;

  const SvgCopiableProfileRow({
    required this.leadingIconPath,
    required this.caption,
    required this.copiableText,
    super.key,
    this.enableDividerTop = false,
  });

  @override
  Widget build(BuildContext context) {
    return CopiableProfileRow(
      caption: caption,
      copiableText: copiableText,
      enableDividerTop: enableDividerTop,
      leadingIcon: SvgPicture.asset(
        leadingIconPath,
        width: ChatProfileInfoStyle.iconSize,
        height: ChatProfileInfoStyle.iconSize,
        colorFilter: ColorFilter.mode(
          Theme.of(context).colorScheme.onSurfaceVariant,
          BlendMode.srcIn,
        ),
      ),
    );
  }
}
