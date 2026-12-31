import 'package:twake_chat/providers/can_create_tasks_provider.dart';
import 'package:twake_chat/providers/drive_config_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/chat/chat_actions.dart';
import 'package:twake_chat/pages/chat/chat_input_row_style.dart';
import 'package:twake_chat/pages/gif_picker/providers/gif_search_placeholder_provider.dart';

class AttachmentMenuButton extends ConsumerWidget {
  const AttachmentMenuButton({
    super.key,
    required this.onSelected,
    required this.allowsPoll,
    this.iconColor,
  });

  final ValueChanged<AttachmentMenuAction> onSelected;
  final bool allowsPoll;
  final Color? iconColor;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final driveEnabled = ref.watch(driveConfigProvider).isEnabled;
    final gifEnabled = ref.watch(gifSearchPlaceholderProvider).value != null;
    final allowsTask = ref.watch(canCreateTasksProvider);
    return PopupMenuButton<AttachmentMenuAction>(
      tooltip: L10n.of(context)!.more,
      iconSize: ChatInputRowStyle.chatInputRowMoreBtnSize,
      icon: Icon(Icons.add_circle_outline, color: iconColor),
      onSelected: onSelected,
      itemBuilder: (context) => [
        for (final action in AttachmentMenuAction.available(
          driveEnabled: driveEnabled,
          gifEnabled: gifEnabled,
          allowsPoll: allowsPoll,
          allowsTask: allowsTask,
        ))
          PopupMenuItem<AttachmentMenuAction>(
            value: action,
            child: Row(
              children: [
                action.buildIcon(),
                const SizedBox(width: 12),
                Text(action.getTitle(context)),
              ],
            ),
          ),
      ],
    );
  }
}
