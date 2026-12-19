import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:twake_chat/config/go_routes/app_routes.dart';
import 'package:twake_chat/domain/shared_chats/entities/shared_chat.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/shared_chats/providers/shared_chats_provider.dart';
import 'package:twake_chat/pages/shared_chats/widgets/shared_chats_section_style.dart';
import 'package:twake_chat/utils/platform_infos.dart';
import 'package:twake_chat/widgets/avatar/avatar.dart';

class SharedChatsSection extends ConsumerWidget {
  const SharedChatsSection({
    required this.userId,
    this.onNewChatOpen,
    super.key,
  });

  final String? userId;

  final VoidCallback? onNewChatOpen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final userId = this.userId;
    final chats = userId == null
        ? null
        : ref.watch(sharedChatsProvider(userId)).value;
    if (chats == null || chats.isEmpty) return const SizedBox.shrink();
    const style = SharedChatsSectionStyle();
    final rowHeight = style.rowHeightOf(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        const SizedBox(height: SharedChatsSectionStyle.topSpacing),
        Container(
          height: style.headingHeightOf(context),
          padding: SharedChatsSectionStyle.headingPadding,
          alignment: AlignmentDirectional.centerStart,
          child: Text(
            L10n.of(context)!.chatsInCommon,
            style: style.headingTextStyle(context),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        Material(
          color: LinagoraSysColors.material().onPrimary,
          clipBehavior: Clip.antiAlias,
          shape: RoundedRectangleBorder(
            borderRadius: SharedChatsSectionStyle.cardBorderRadius,
            side: BorderSide(
              color: LinagoraRefColors.material().neutral[90] ?? Colors.black,
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              vertical: SharedChatsSectionStyle.cardVerticalPadding,
            ),
            child: Column(
              children: [
                for (final chat in chats)
                  _SharedChatRow(
                    key: ValueKey(chat.roomId),
                    chat: chat,
                    height: rowHeight,
                    onNewChatOpen: onNewChatOpen,
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _SharedChatRow extends StatelessWidget {
  const _SharedChatRow({
    required this.chat,
    required this.height,
    required this.onNewChatOpen,
    super.key,
  });

  final SharedChat chat;

  final double height;

  final VoidCallback? onNewChatOpen;

  VoidCallback? _closeProfileIn(BuildContext context) {
    if (PlatformInfos.isMobile) {
      return () => Navigator.of(context).popUntil(
        (route) =>
            route.isFirst ||
            (route.settings.name?.startsWith(RoomRoute.pathPrefix) ?? false),
      );
    }
    return onNewChatOpen;
  }

  VoidCallback? _openRoomIn(BuildContext context) {
    final closeProfile = _closeProfileIn(context);
    if (closeProfile == null) return null;
    return () {
      final router = GoRouter.of(context);
      closeProfile();
      router.go(RoomRoute(roomid: chat.roomId).location);
    };
  }

  @override
  Widget build(BuildContext context) {
    final openRoom = _openRoomIn(context);
    return InkWell(
      onTap: openRoom,
      child: Container(
        height: height,
        padding: SharedChatsSectionStyle.rowPadding,
        child: Row(
          children: [
            Avatar(
              mxContent: chat.avatar,
              name: chat.name,
              size: SharedChatsSectionStyle.avatarSize,
              fontSize: SharedChatsSectionStyle.avatarFontSize,
              onTap: openRoom,
            ),
            const SizedBox(width: SharedChatsSectionStyle.avatarSpacing),
            Expanded(
              child: Text(
                chat.name,
                style: const SharedChatsSectionStyle().nameTextStyle(context),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
