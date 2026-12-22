import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:twake_chat/config/go_routes/app_routes.dart';
import 'package:twake_chat/data/assistant/models/question_message_reader.provider.dart';
import 'package:twake_chat/pages/assistant/widgets/assistant_question_answers.dart';
import 'package:twake_chat/pages/chat/events/message/message_style.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/thread/movable_message_extension.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/thread/thread_rules.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/thread/thread_resolved.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/thread/thread_summary.dart';
import 'package:twake_chat/pages/chat/chat.dart';
import 'package:twake_chat/pages/chat/thread/thread_summary_card.dart';
import 'package:twake_chat/pages/chat/events/images_builder/media_album_scope.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/media_album_context_extension.dart';
import 'package:twake_chat/pages/chat/events/message/message.dart';
import 'package:twake_chat/presentation/model/search/presentation_search.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/event_extension.dart';
import 'package:twake_chat/utils/platform_infos.dart';
import 'package:twake_chat/widgets/context_menu/context_menu_action.dart';
import 'package:flutter/material.dart';
import 'package:matrix/matrix.dart';

class ChatEventListItem extends StatelessWidget {
  const ChatEventListItem({
    super.key,
    required this.controller,
    required this.event,
    required this.index,
    required this.constraints,
    this.previousEvent,
    this.nextEvent,
    this.albumMembers,
    this.hiddenAlbumMember = false,
    this.readers = const [],
  });

  final ChatController controller;
  final Event event;
  final int index;
  final BoxConstraints constraints;
  final Event? previousEvent;
  final Event? nextEvent;

  /// Set on the leader of an album (oldest first); the other members pass
  /// [hiddenAlbumMember]. Both are ignored in select mode so that every
  /// image can be selected on its own.
  final List<Event>? albumMembers;
  final bool hiddenAlbumMember;

  /// Who stopped reading at [event], when it is an own message.
  final List<User> readers;

  @override
  Widget build(BuildContext context) {
    if (!controller.isEventVisible(event)) return const SizedBox();
    if (hiddenAlbumMember && !controller.selectMode) {
      return SizedBox(key: GlobalObjectKey(event.eventId));
    }
    final message = withAssistantQuestion(_buildMessage(context));
    final members = albumMembers;
    if (members == null || controller.selectMode) return message;
    return MediaAlbumScope<Event>(
      members: members,
      idOf: mediaAlbumEventId,
      child: message,
    );
  }

  @visibleForTesting
  void Function(Event)? moveToThread({required bool startsThread}) {
    final timeline = controller.timeline;
    if (timeline == null || albumMembers != null) return null;
    final message = event.toMovableMessage(
      timeline: timeline,
      startsThread: startsThread,
      inThreadScreen: controller.isThread,
    );
    if (!controller.canMoveToThread(message)) return null;
    return (_) => controller.moveToThreadAction(
      message,
      content: () => event.threadCopyContent(timeline),
    );
  }

  @visibleForTesting
  Widget withAssistantQuestion(Widget message) {
    final userId = event.room.client.userID;
    if (userId == null || event.senderId == userId || controller.isThread) {
      return message;
    }
    final timeline = controller.timeline!;
    return Consumer(
      builder: (context, ref, _) {
        final reader = ref.watch(questionMessageReaderProvider);
        if (!reader.marksQuestion(event, timeline)) return message;
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            message,
            if (!controller.selectMode)
              SizeChangedLayoutNotifier(
                child: AssistantQuestionAnswers(
                  userId: userId,
                  roomId: event.room.id,
                  askerId: event.senderId,
                  eventId: event.eventId,
                  readMessages: () => reader.read(timeline),
                  padding: EdgeInsetsDirectional.only(
                    start:
                        LinagoraSpacing.base +
                        (event.room.isDirectChat
                            ? 0
                            : MessageStyle.avatarSize +
                                  MessageStyle.paddingAvatar.right),
                    top: LinagoraSpacing.base / 2,
                  ),
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _buildMessage(BuildContext context) {
    final threadSummary = controller.threadSummaryOf(event);
    final canStartThread = ThreadRules.canStartThread(
      event,
      hasThread: threadSummary != null,
      inThreadScreen: controller.isThread,
    );

    return Message(
      // The room's Chat stays mounted under the thread screen and can show
      // the same event: a second GlobalObjectKey for it would throw.
      key: controller.isThread
          ? ValueKey(event.eventId)
          : GlobalObjectKey(event.eventId),
      event,
      autoScrollController: controller.scrollController,
      scrollIndex: index,
      matrixState: controller.matrix!,
      inThread: controller.isThread,
      threadCard: threadSummary == null
          ? null
          : _summaryCard(context, threadSummary),
      onStartThread: canStartThread
          ? (root) => _openThread(context, start: true, root: root)
          : null,
      onMoveToThread: moveToThread(startsThread: threadSummary != null),
      onSwipe: (direction) => controller.replyAction(replyTo: event),
      onAvatarTap: (Event event) => controller.onContactTap(
        contactPresentationSearch: event.senderFromMemoryOrFallback
            .toContactPresentationSearch(),
        context: context,
        path: 'rooms',
      ),
      onSelect: controller.onSelectMessage,
      selectMode: controller.selectMode,
      maxWidth: constraints.maxWidth,
      // The thread list has no GlobalObjectKey rows: scroll by index there.
      scrollToEventId: (String eventId) => controller.isThread
          ? controller.scrollToThreadEvent(eventId)
          : controller.scrollToEventId(eventId, highlight: true),
      selected: controller.selectedEvents.any(
        (e) => e.eventId == event.eventId,
      ),
      timeline: controller.timeline!,
      readers: readers,
      previousEvent: previousEvent,
      nextEvent: nextEvent,
      onHover: (isHover, event) => controller.onHover(isHover, event),
      isHoverNotifier: controller.focusHover,
      highlightedEventIdNotifier: controller.highlightedEventIdNotifier,
      listHorizontalActionMenu: controller.listHorizontalActionMenuBuilder(
        event,
      ),
      onMenuAction: controller.handleHorizontalActionMenu,
      hideKeyboardChatScreen: controller.onHideKeyboardAndEmoji,
      markedUnreadLocation: controller.unreadReceivedMessageLocation,
      timestampCallback: (event) {
        controller.handleDisplayStickyTimestamp(event.originServerTs);
      },
      // The leader draws the whole album: report its newest image as read.
      onEventVisible: (event) => controller.onEventVisible(
        controller.selectMode ? event : albumMembers?.last ?? event,
      ),
      onDisplayEmojiReaction: controller.onDisplayEmojiReaction,
      onHideEmojiReaction: controller.onHideEmojiReaction,
      listAction: controller.listHorizontalActionMenuBuilder(event).map((
        action,
      ) {
        return ContextMenuAction(name: action.action.name);
      }).toList(),
      onPickEmojiReaction: () {},
      onToggleEmojiReaction: (emoji, event) =>
          controller.toggleReactionAction(emoji: emoji, event: event),
      onForward: (event) {
        controller.forwardEventsAction(event: event);
      },
      onReply: (event) {
        controller.replyAction(replyTo: event);
      },
      onCopy: controller.copyEventsAction,
      onCopyLink: (event) => unawaited(controller.copyMessageLinkAction(event)),
      onCreateTask: (event) => unawaited(controller.createTaskAction(event)),
      onPin: (event) {
        controller.pinEventAction(event);
      },
      onSaveToDownload: (event) => PlatformInfos.isIOS
          ? event.shareFile(context)
          : controller.saveSelectedEventToDownloadAndroid(context, event),
      onSaveToGallery: (event) =>
          controller.saveSelectedEventToGallery(context, event),
      onForwardAlbum: (events) =>
          controller.forwardEventsAction(albumEvents: events),
      onSaveAlbumToGallery: (events) =>
          controller.saveAlbumToGallery(context, events),
      onDeleteAlbum: controller.deleteAlbumAction,
      onReportAlbum: (events) =>
          controller.reportEventAction(events.first, albumEvents: events),
      onSelectAlbum: controller.selectEvents,
      onCopyAlbumCaption: controller.copyAlbumCaptionAction,
      onToggleAlbumReaction: (emoji, events) => controller.toggleReactionAction(
        emoji: emoji,
        event: events.first,
        albumEvents: events,
      ),
      onTapMoreButton: controller.handleOnTapMoreButtonOnWeb,
      onEdit: (event) {
        controller.editAction(editEvent: event);
      },
      onDelete: (context, event) {
        controller.deleteEventAction(context, event);
      },
      recentEmojiFuture: controller.getRecentEmoji(),
      onReport: controller.reportEventAction,
      onRetryTextMessage: controller.retryTextMessage,
    );
  }

  void _openThread(BuildContext context, {bool start = false, Event? root}) =>
      ThreadRoute(
        roomid: event.room.id,
        rootid: (root ?? event).eventId,
        start: start,
      ).push<void>(context);

  Widget _summaryCard(BuildContext context, ThreadSummary summary) =>
      ListenableBuilder(
        listenable: Listenable.merge([
          controller.threadUnreadStore,
          controller.threadUnreadStore?.resolvedChanges,
        ]),
        builder: (context, _) => ThreadSummaryCard(
          replyCount: summary.replyCount,
          repliers: summary.repliers,
          unreadCount: controller.threadUnreadCount(event.eventId),
          isResolved: event.room.isThreadResolved(event.eventId),
          onOwnBubble: event.isOwnMessage,
          onTap: () => _openThread(context),
        ),
      );
}
