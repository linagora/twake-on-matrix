import 'package:twake_chat/config/themes.dart';
import 'package:twake_chat/pages/chat/events/images_builder/image_placeholder.dart';
import 'package:twake_chat/pages/chat_list/chat_list_file_preview.dart';
import 'package:twake_chat/presentation/decorators/chat_list/subtitle_image_preview_style.dart';
import 'package:twake_chat/presentation/decorators/chat_list/subtitle_text_style_decorator/subtitle_text_style_view.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/event_extension.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/matrix_locals.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/push_off_rule_extension.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/threaded_read_receipt_extension.dart';
import 'package:twake_chat/utils/thread_unread/thread_unread_store.dart';
import 'package:twake_chat/widgets/mxc_image.dart';
import 'package:flutter/material.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:matrix/matrix.dart';

mixin ChatListItemMixin {
  Widget textContentWidget(
    Room room,
    Event? lastEvent,
    BuildContext context,
    bool isGroup,
    bool unread,
  ) {
    return _textContentFutureBuilder(context, room, isGroup, lastEvent);
  }

  Widget _textContentFutureBuilder(
    BuildContext context,
    Room room,
    bool isGroup,
    Event? event,
  ) {
    if (event == null) return const SizedBox.shrink();
    if (event.isAFile && room.membership != Membership.invite) {
      return ChatListFilePreview(
        iconPath: event.chatListFileIcon,
        text: event.chatListFileText,
        maxLines: isGroup ? 1 : 2,
        style: TwakeThemes.listItemSubtitleStyle(context),
      );
    }
    return FutureBuilder<String>(
      future: event.calcLocalizedBodyRemoveBreakLine(L10n.of(context)!),
      builder: (context, snapshot) {
        return Text(
          room.membership == Membership.invite
              ? L10n.of(context)!.youAreInvitedToThisChat
              : snapshot.data ??
                    event.calcLocalizedBodyFallback(
                      MatrixLocals(L10n.of(context)!),
                      hideReply: true,
                      hideEdit: true,
                      plaintextBody: true,
                      removeMarkdown: true,
                    ),
          softWrap: false,
          maxLines: isGroup ? 1 : 2,
          overflow: TextOverflow.ellipsis,
          style: TwakeThemes.listItemSubtitleStyle(context),
        );
      },
    );
  }

  Widget typingTextWidget(String typingText, BuildContext context) {
    final displayedTypingText = "$typingText…";
    return Text(
      displayedTypingText,
      style: TwakeThemes.listItemSubtitleStyle(context),
      maxLines: 2,
      softWrap: true,
    );
  }

  Widget chatListItemSubtitleForGroup({
    required BuildContext context,
    required Room room,
    Event? event,
  }) {
    if (room.membership == Membership.invite) {
      return Text(
        L10n.of(context)!.youAreInvitedToThisChat,
        softWrap: false,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: ChatListSubSubtitleTextStyleView.textStyle.textStyle(
          room,
          context,
        ),
      );
    }

    return FutureBuilder<User?>(
      future: event?.fetchSenderUser(),
      builder: (context, snapshot) =>
          _subTitleFutureBuilder(context, room, event, snapshot.data),
    );
  }

  Widget _subTitleFutureBuilder(
    BuildContext context,
    Room room,
    Event? event,
    User? user,
  ) {
    if (user == null || event == null) return const SizedBox.shrink();

    final subscriptions = event.calcLocalizedBodyFallbackRemoveBreakLine(
      L10n.of(context)!,
    );
    if (event.isAFile == true) {
      return ChatListFilePreview(
        iconPath: event.chatListFileIcon,
        text: "${user.calcDisplayname()}: ${event.chatListFileText}",
        maxLines: 2,
        style: ChatListSubSubtitleTextStyleView.textStyle.textStyle(
          room,
          context,
        ),
      );
    }

    return Column(
      mainAxisAlignment: MainAxisAlignment.start,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          user.calcDisplayname(),
          overflow: TextOverflow.ellipsis,
          maxLines: 1,
          softWrap: false,
          style: TwakeThemes.listItemSubtitleStyle(
            context,
          ).copyWith(color: Theme.of(context).colorScheme.onSurface),
        ),
        event.messageType == MessageTypes.Image ||
                event.messageType == MessageTypes.Video
            ? chatListItemMediaPreviewSubTitle(context, event)
            : Text(
                subscriptions,
                softWrap: false,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TwakeThemes.listItemSubtitleStyle(context),
              ),
      ],
    );
  }

  Widget chatListItemMediaPreviewSubTitle(BuildContext context, Event? event) {
    final kindOfMedia = event?.messageType == MessageTypes.Image
        ? L10n.of(context)!.photo
        : L10n.of(context)!.video;
    final label = event?.chatListMediaCaption ?? kindOfMedia;
    return Row(
      children: [
        if (event == null || event.status != EventStatus.synced)
          const SizedBox.shrink()
        else
          SizedBox(
            height: SubtitleImagePreviewStyle.height,
            width: SubtitleImagePreviewStyle.width,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(
                SubtitleImagePreviewStyle.borderRadius,
              ),
              child: MxcImage(
                key: ValueKey(event.eventId),
                cacheKey: event.eventId,
                event: event,
                placeholder: (context) => ImagePlaceholder(
                  event: event,
                  width: SubtitleImagePreviewStyle.width,
                  height: SubtitleImagePreviewStyle.height,
                  fit: SubtitleImagePreviewStyle.fit,
                ),
                fit: SubtitleImagePreviewStyle.fit,
                enableHeroAnimation: false,
              ),
            ),
          ),
        Flexible(
          child: Padding(
            padding: SubtitleImagePreviewStyle.labelPadding,
            child: Text(
              label,
              softWrap: false,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TwakeThemes.listItemSubtitleStyle(context),
            ),
          ),
        ),
      ],
    );
  }

  bool hasWaitingAssistantRequest(int waitingAssistantRequests) =>
      waitingAssistantRequests > 0;

  bool showsMentionMarker(Room room, {required int waitingAssistantRequests}) =>
      hasWaitingAssistantRequest(waitingAssistantRequests) ||
      (room.highlightCount > 0 && room.isUnreadOrInvitedWithThreads);

  bool showsUnreadBadge(Room room, {int waitingAssistantRequests = 0}) =>
      room.membership == Membership.invite ||
      room.highlightCountWithThreads > 0 ||
      hasWaitingAssistantRequest(waitingAssistantRequests) ||
      hasNewMessage(room) ||
      room.markedUnread;

  bool hasNewMessage(Room room) {
    // If there's a notification count, definitely has new messages
    if (room.unreadBadgeCount > 0) {
      return true;
    }

    if (room.hasNewMessagesWithThreads && _showsNewMessagesWithoutCount(room)) {
      return true;
    }

    // For notify rooms, only trust notificationCount to avoid race conditions
    // Don't use hasNewMessages as it can lag behind the actual read state
    return false;
  }

  bool _showsNewMessagesWithoutCount(Room room) => switch (room.pushRuleState) {
    PushRuleState.mentionsOnly => true,
    PushRuleState.dontNotify => false,
    PushRuleState.notify => room.client.hasEnabledPushOffRule(room.id),
  };
}
