import 'package:flutter/material.dart';
import 'package:twake_chat/pages/forward/recent_chat_list_style.dart';

class ForwardChatRow extends StatelessWidget {
  const ForwardChatRow({
    super.key,
    required this.onTap,
    required this.selector,
    required this.avatar,
    required this.title,
  });

  final VoidCallback onTap;
  final Widget selector;
  final Widget avatar;
  final Widget title;

  @override
  Widget build(BuildContext context) {
    return Material(
      borderRadius: RecentChatListStyle.borderRadiusItem,
      color: Theme.of(context).colorScheme.surfaceContainerLowest,
      child: MergeSemantics(
        child: InkWell(
          borderRadius: RecentChatListStyle.borderRadiusItem,
          onTap: onTap,
          child: Padding(
            padding: RecentChatListStyle.paddingVerticalBetweenItem,
            child: Row(
              children: [
                selector,
                avatar,
                Expanded(
                  child: Padding(
                    padding: RecentChatListStyle.paddingHorizontalBetweenItem,
                    child: title,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
