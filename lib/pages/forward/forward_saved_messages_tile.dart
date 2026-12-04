import 'package:flutter/material.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/forward/forward_chat_row.dart';
import 'package:twake_chat/widgets/avatar/saved_messages_avatar.dart';

class ForwardSavedMessagesTile extends StatelessWidget {
  const ForwardSavedMessagesTile({
    super.key,
    required this.isSelectedNotifier,
    required this.onTap,
  });

  final ValueNotifier<bool> isSelectedNotifier;

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ForwardChatRow(
      onTap: onTap,
      selector: ValueListenableBuilder<bool>(
        valueListenable: isSelectedNotifier,
        builder: (context, isSelected, _) =>
            Checkbox(value: isSelected, onChanged: (_) => onTap()),
      ),
      avatar: const SavedMessagesAvatar(),
      title: Text(
        L10n.of(context)!.savedMessagesRoom,
        overflow: TextOverflow.ellipsis,
        maxLines: 1,
        style: ListItemStyle.titleTextStyle(),
      ),
    );
  }
}
