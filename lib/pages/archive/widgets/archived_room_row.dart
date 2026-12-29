import 'package:flutter/material.dart';
import 'package:twake_chat/domain/archived_rooms/entities/archive_entry.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/chat_list/chat_list_item_style.dart';
import 'package:twake_chat/widgets/avatar/avatar.dart';

class ArchivedRoomRow extends StatelessWidget {
  const ArchivedRoomRow({
    required this.room,
    required this.onRejoin,
    required this.onForget,
    this.onTap,
    super.key,
  });

  final ArchiveEntry room;
  final VoidCallback? onRejoin;
  final VoidCallback? onForget;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final avatarUrl = room.avatarUrl;
    return ListTile(
      onTap: onTap,
      leading: Avatar(
        mxContent: avatarUrl == null ? null : Uri.tryParse(avatarUrl),
        name: room.displayName,
        size: ChatListItemStyle.compactAvatarSize,
      ),
      title: Text(
        room.displayName,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextButton(
            onPressed: onRejoin,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 96),
              child: Text(
                L10n.of(context)!.rejoin,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
              ),
            ),
          ),
          IconButton(
            onPressed: onForget,
            tooltip: L10n.of(context)!.forget,
            color: Theme.of(context).colorScheme.error,
            icon: const Icon(Icons.delete_outline),
          ),
        ],
      ),
    );
  }
}
