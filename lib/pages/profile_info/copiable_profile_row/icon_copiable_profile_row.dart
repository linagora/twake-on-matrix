import 'package:twake_chat/pages/profile_info/copiable_profile_row/copiable_profile_row.dart';
import 'package:twake_chat/pages/chat_profile_info/chat_profile_info_style.dart';
import 'package:flutter/material.dart';

class IconCopiableProfileRow extends StatelessWidget {
  final IconData icon;
  final String caption;
  final String copiableText;
  final bool enableDividerTop;

  const IconCopiableProfileRow({
    required this.icon,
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
      leadingIcon: Icon(
        icon,
        size: ChatProfileInfoStyle.iconSize,
        color: Theme.of(context).colorScheme.onSurfaceVariant,
      ),
    );
  }
}
