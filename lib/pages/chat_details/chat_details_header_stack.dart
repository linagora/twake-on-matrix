import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/chat_details/chat_details_group_actions_view.dart';
import 'package:twake_chat/pages/chat_details/chat_details_group_info_background_view.dart';
import 'package:twake_chat/pages/chat_details/chat_details_group_information_view.dart';
import 'package:twake_chat/pages/chat_details/chat_details_view_style.dart';
import 'package:twake_chat/presentation/extensions/room_summary_extension.dart';
import 'package:twake_chat/widgets/avatar/secondary_avatar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:twake_chat/domain/saved_messages_room/usecases/watch_saved_messages_room_usecase.provider.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/notes_room_extension.dart';
import 'package:matrix/matrix.dart';

class ChatDetailsHeaderStack extends ConsumerWidget {
  const ChatDetailsHeaderStack({
    super.key,
    required this.room,
    required this.animationController,
    required this.groupInfoHeight,
    required this.maxGroupInfoHeight,
    this.onMessage,
    this.onSearch,
    this.onShare,
    required this.onToggleNotification,
    required this.muteNotifier,
    required this.onGroupInfoTap,
  });

  final Room room;
  final AnimationController animationController;
  final double groupInfoHeight;
  final double maxGroupInfoHeight;
  final VoidCallback? onMessage;
  final VoidCallback? onSearch;
  final VoidCallback? onShare;
  final VoidCallback onToggleNotification;
  final ValueNotifier<PushRuleState> muteNotifier;
  final VoidCallback onGroupInfoTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = L10n.of(context)!;
    final name =
        ref.watch(
          savedMessagesRoomIdProvider.select(
            (id) => room.isSavedMessagesRoom(id.value),
          ),
        )
        ? l10n.savedMessagesRoom
        : room.getLocalizedDisplayname();
    return Stack(
      children: [
        Positioned.fill(
          child: SecondaryAvatar(
            animationController: animationController,
            mxContent: room.avatar,
            name: name,
            fontSize: ChatDetailViewStyle.avatarFontSize,
          ),
        ),
        Positioned.fill(
          top: 83,
          child: ChatDetailsGroupInfoBackgroundView(
            animationController: animationController,
          ),
        ),
        Column(
          children: [
            ChatDetailsGroupInformationView(
              height: groupInfoHeight,
              maxHeight: maxGroupInfoHeight,
              animationController: animationController,
              displayName: name,
              subTitle: room.summary.actualMembersCount > 0
                  ? l10n.countMembers(room.summary.actualMembersCount)
                  : '',
              onTap: onGroupInfoTap,
            ),
            ChatDetailsGroupActionsView(
              onMessage: onMessage,
              onSearch: onSearch,
              onShare: onShare,
              onToggleNotification: onToggleNotification,
              muteNotifier: muteNotifier,
              animationController: animationController,
            ),
          ],
        ),
      ],
    );
  }
}
