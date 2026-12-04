import 'package:twake_chat/pages/chat_list/chat_list_item_title.dart';
import 'package:twake_chat/pages/forward/forward_chat_row.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/matrix_locals.dart';
import 'package:twake_chat/widgets/avatar/avatar.dart';
import 'package:flutter/material.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';

class ForwardRecentChatList extends StatelessWidget {
  const ForwardRecentChatList({
    super.key,
    required this.rooms,
    required this.recentChatScrollController,
    required this.onSelectedChat,
    required this.selectedChatNotifier,
  });

  final List<Room> rooms;

  final ScrollController recentChatScrollController;

  final ValueNotifier<List<String>> selectedChatNotifier;

  final void Function(String roomId) onSelectedChat;

  @override
  Widget build(BuildContext context) {
    return ListView.builder(
      padding: EdgeInsets.zero,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      controller: recentChatScrollController,
      itemCount: rooms.length,
      itemBuilder: (BuildContext context, int index) {
        final room = rooms[index];
        return ForwardChatRow(
          onTap: () => onSelectedChat(room.id),
          selector: ValueListenableBuilder<List<String>>(
            valueListenable: selectedChatNotifier,
            builder: (context, selectedChats, _) => Checkbox(
              value: selectedChats.contains(room.id),
              onChanged: (_) => onSelectedChat(room.id),
            ),
          ),
          avatar: Avatar(
            mxContent: room.avatar,
            name: room.getLocalizedDisplayname(MatrixLocals(L10n.of(context)!)),
            onTap: null,
          ),
          title: ChatListItemTitle(room: room),
        );
      },
    );
  }
}
