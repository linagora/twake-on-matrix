import 'package:twake_chat/utils/thread_unread/thread_unread_store.dart';
import 'dart:async';

import 'package:twake_chat/config/app_config.dart';
import 'package:twake_chat/config/themes.dart';
import 'package:twake_chat/data/assistant_consent/models/room_assistant_consent_reader.provider.dart';
import 'package:twake_chat/domain/model/room/room_preview_result.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/chat/seen_by_row.dart';
import 'package:twake_chat/pages/chat/typing_timer_wrapper.dart';
import 'package:twake_chat/pages/chat_list/chat_list_item_style.dart';
import 'package:twake_chat/pages/chat_list/chat_preview_text.dart';
import 'package:twake_chat/presentation/decorators/chat_list/subtitle_text_style_decorator/subtitle_text_style_view.dart';
import 'package:twake_chat/presentation/mixins/chat_list_item_mixin.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/matrix_locals.dart';
import 'package:twake_chat/utils/room_status_extension.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/threaded_read_receipt_extension.dart';

class ChatListItemSubtitle extends ConsumerWidget with ChatListItemMixin {
  final Room room;
  final RoomPreviewResult? previewResult;

  const ChatListItemSubtitle({
    super.key,
    required this.room,
    this.previewResult,
  });

  /// Every row listens to the whole store: a change of one room's thread
  /// counters rebuilds every visible row, not only that room's.
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final reader = ref.watch(roomAssistantConsentReaderProvider);
    return ListenableBuilder(
      listenable: Listenable.merge([?room.client.threadUnread]),
      builder: (context, _) =>
          _buildContent(context, reader.waitingCountOf(room)),
    );
  }

  Widget _buildContent(BuildContext context, int waitingAssistantRequests) {
    final L10n l10n = L10n.of(context)!;
    final String typingText = room.getLocalizedTypingText(l10n);
    final bool isGroup = !room.isDirectChat;
    final double unreadBadgeSize = ChatListItemStyle.unreadBadgeSize(
      room.isUnreadOrInvitedWithThreads,
      room.hasNewMessagesWithThreads,
      room.unreadBadgeCount > 0,
    );
    final (Event? lastEvent, List<User> seenByUsers) = switch (previewResult) {
      RoomPreviewFound(:final event, :final seenByUsers) => (
        event,
        seenByUsers,
      ),
      _ => (null, const []),
    };
    final bool isMediaEvent =
        lastEvent?.messageType == MessageTypes.Image ||
        lastEvent?.messageType == MessageTypes.Video;

    final TextTheme textScheme = Theme.of(context).textTheme;
    final mentionBadge = _badgeColors(
      context,
      mention: true,
      waitingAssistantRequests: waitingAssistantRequests,
    );
    final countBadge = _badgeColors(
      context,
      mention: room.highlightCountWithThreads > 0,
      waitingAssistantRequests: waitingAssistantRequests,
    );

    return Row(
      mainAxisAlignment: .start,
      crossAxisAlignment: .start,
      children: <Widget>[
        Expanded(
          child: _buildMainSubtitleContent(
            context,
            l10n,
            lastEvent,
            typingText,
            isGroup,
            isMediaEvent,
          ),
        ),
        const SizedBox(width: 8),
        FutureBuilder<String>(
          future:
              lastEvent?.calcLocalizedBody(
                MatrixLocals(l10n),
                hideReply: true,
                hideEdit: true,
                plaintextBody: true,
                removeMarkdown: true,
              ) ??
              Future.value(''),
          builder: (context, snapshot) {
            if (snapshot.data == null ||
                snapshot.data!.isEmpty ||
                lastEvent == null) {
              return const SizedBox.shrink();
            }
            final showsMention = showsMentionMarker(
              room,
              waitingAssistantRequests: waitingAssistantRequests,
            );
            return lastEvent.senderId == room.client.userID &&
                    !hasWaitingAssistantRequest(waitingAssistantRequests)
                ? SeenByRow(
                    eventStatus: lastEvent.status,
                    timelineOverlayMessage: false,
                    size: 20,
                    getSeenByUsers: seenByUsers,
                  )
                : AnimatedContainer(
                    duration: TwakeThemes.animationDuration,
                    curve: TwakeThemes.animationCurve,
                    padding: const .only(bottom: 4),
                    height: ChatListItemStyle.mentionIconWidth,
                    width: showsMention
                        ? ChatListItemStyle.mentionIconWidth
                        : 0,
                    decoration: BoxDecoration(
                      color: mentionBadge.background,
                      borderRadius: .circular(AppConfig.borderRadius),
                    ),
                    child: Center(
                      child: showsMention
                          ? Text(
                              '@',
                              style: TextStyle(
                                color: mentionBadge.foreground,
                                fontSize: textScheme.labelMedium?.fontSize,
                              ),
                            )
                          : const SizedBox.shrink(),
                    ),
                  );
          },
        ),
        const SizedBox(width: ChatListItemStyle.readIconGap),
        AnimatedContainer(
          duration: TwakeThemes.animationDuration,
          curve: TwakeThemes.animationCurve,
          padding: const .symmetric(horizontal: 7),
          height: unreadBadgeSize,
          width: ChatListItemStyle.notificationBadgeSize(
            room.isUnreadOrInvitedWithThreads,
            room.hasNewMessagesWithThreads,
            room.unreadBadgeCount,
          ),
          decoration: BoxDecoration(
            color: countBadge.background,
            borderRadius: .circular(AppConfig.borderRadius),
          ),
          child: Center(
            child: room.unreadBadgeCount > 0
                ? Text(
                    room.unreadBadgeCount.toString(),
                    style: textScheme.labelMedium?.copyWith(
                      letterSpacing: -0.5,
                      color: countBadge.foreground,
                    ),
                  )
                : const SizedBox.shrink(),
          ),
        ),
      ],
    );
  }

  /// The colour says what waits: none when nothing should show (see
  /// [showsUnreadBadge]), grey for a muted room, which wins, red for a
  /// mention, primary for a count or an unread dot (`RoomRow.tsx:228-234`).
  ({Color background, Color foreground}) _badgeColors(
    BuildContext context, {
    required bool mention,
    required int waitingAssistantRequests,
  }) {
    final colorScheme = Theme.of(context).colorScheme;
    if (!showsUnreadBadge(
      room,
      waitingAssistantRequests: waitingAssistantRequests,
    )) {
      return (background: Colors.transparent, foreground: Colors.transparent);
    }
    if (room.membership != Membership.invite &&
        room.pushRuleState == PushRuleState.mentionsOnly) {
      final tw = TwakeUiColors.of(context);
      return (
        background: tw.action.disabledBackground,
        foreground: tw.text.primary,
      );
    }
    return mention
        ? (background: colorScheme.error, foreground: colorScheme.onError)
        : (background: colorScheme.primary, foreground: colorScheme.onPrimary);
  }

  Widget _buildMainSubtitleContent(
    BuildContext context,
    L10n l10n,
    Event? lastEvent,
    String typingText,
    bool isGroup,
    bool isMediaEvent,
  ) {
    final bool showPlaceholder =
        lastEvent == null && room.membership != Membership.invite;

    return TypingTimerWrapper(
      room: room,
      l10n: l10n,
      typingWidget: typingTextWidget(typingText, context),
      notTypingWidget: showPlaceholder
          ? ChatPreviewText(
              previewResult: previewResult,
              style: ChatListSubSubtitleTextStyleView.textStyle.textStyle(
                room,
                context,
              ),
              l10n: l10n,
            )
          : isGroup
          ? chatListItemSubtitleForGroup(
              context: context,
              room: room,
              event: lastEvent,
            )
          : isMediaEvent
          ? chatListItemMediaPreviewSubTitle(context, lastEvent)
          : textContentWidget(
              room,
              lastEvent,
              context,
              isGroup,
              room.isUnreadOrInvitedWithThreads,
            ),
    );
  }
}
