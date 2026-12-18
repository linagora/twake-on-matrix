import 'package:twake_chat/domain/model/extensions/homeserver_summary_extensions.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/media_album_context_extension.dart';
import 'package:twake_chat/pages/chat/events/message/message_content_builder_mixin.dart';
import 'package:twake_chat/pages/chat/events/message/message_style.dart';
import 'package:twake_chat/pages/chat/events/message_time.dart';
import 'package:twake_chat/providers/login_homeserver_summary_provider.dart';
import 'package:twake_chat/utils/voip/video_call_helper.dart';
import 'package:twake_chat/pages/chat/optional_padding.dart';
import 'package:twake_chat/pages/chat/optional_selection_container_disabled.dart';
import 'package:twake_chat/pages/chat/optional_stack.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/event_extension.dart';
import 'package:twake_chat/utils/platform_infos.dart';
import 'package:flutter/material.dart';
import 'package:twake_chat/providers/personalization/display_preferences_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:twake_chat/pages/chat/events/message_content.dart';
import 'package:twake_chat/pages/translation/widgets/message_translation_frame.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/translation/event_translation_extension.dart';
import 'package:matrix/matrix.dart' hide Visibility;
import 'message.dart';

class MessageContentBuilder extends ConsumerWidget
    with MessageContentBuilderMixin {
  final Event event;
  final Timeline timeline;
  final void Function(Event)? onSelect;
  final Event? nextEvent;
  final bool selectMode;
  final Future<void> Function(Event)? onRetryTextMessage;

  /// True on the thread screen.
  final bool inThread;
  final bool hasTimeBelow;

  const MessageContentBuilder({
    super.key,
    required this.event,
    required this.timeline,
    this.onSelect,
    this.nextEvent,
    this.selectMode = true,
    this.onRetryTextMessage,
    this.inThread = false,
    this.hasTimeBelow = false,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final textColor = Theme.of(context).colorScheme.onSurface;
        final timelineOverlay = context.albumTimelineOverlayFor(event);
        final displayEvent = event.getDisplayEventWithoutEditEvent(timeline);
        final noPadding = {
          MessageTypes.File,
          MessageTypes.Audio,
        }.contains(event.messageType);
        final sizeMessageBubble = getSizeMessageBubbleWidth(
          context,
          event: event,
          maxWidth: constraints.maxWidth,
          hideDisplayName: event.hideDisplayName(
            nextEvent,
            isMobile: Message.responsiveUtils.isMobile(context),
            alignOwnRight: ref.watch(alignOwnMessagesRightProvider),
          ),
          isEdited: event.hasAggregatedEvents(timeline, RelationshipTypes.edit),
          timeline: timeline,
        );
        final stepWidth = sizeMessageBubble?.totalMessageWidth;
        final isNeedAddNewLine = sizeMessageBubble?.isNeedAddNewLine ?? false;
        final latestVersion = event.latestVersion(timeline);
        final isMeeting = displayEvent.meeting != null;
        final isTextMessageError =
            latestVersion.status.isError &&
            latestVersion.messageType == MessageTypes.Text;
        final videoCallBaseUrl = ref.watch(
          loginHomeserverSummaryProvider.select(
            (summary) => summary?.videoCallBaseUrl,
          ),
        );
        final timestamp = Padding(
          padding: MessageStyle.paddingTimestamp,
          child: MessageTime(
            timelineOverlayMessage: timelineOverlay,
            event: event,
            showSeenIcon: event.isOwnMessage,
            timeline: timeline,
            room: event.room,
            onRetryTextMessage: onRetryTextMessage,
          ),
        );
        final content = MessageContent(
          displayEvent,
          inThread: inThread,
          videoCallBaseUrl: videoCallBaseUrl,
          textColor: textColor,
          textWidth: stepWidth,
          endOfBubbleWidget: timestamp,
          onTapSelectMode: () => selectMode ? onSelect!(event) : null,
          onTapPreview: !selectMode ? () {} : null,
          ownMessage: event.isOwnMessage,
          timeline: timeline,
        );
        final translatable = displayEvent.translatableMessage;

        return OptionalPadding(
          padding: const EdgeInsets.only(bottom: 8),
          isEnabled: !noPadding && !timelineOverlay,
          child: IntrinsicWidth(
            stepWidth:
                isContainsTagName(event) ||
                    isContainsSpecialHTMLTag(event) ||
                    context.albumHasCaptionOrReply(event) ||
                    isMeeting ||
                    VideoCallHelper.extractUrl(event, videoCallBaseUrl) != null
                ? null
                : stepWidth,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                OptionalStack(
                  isEnabled: timelineOverlay,
                  children: [
                    if (translatable.isTranslatable)
                      MessageTranslationFrame(
                        roomId: event.room.id,
                        message: translatable,
                        original: content,
                        timestamp: timestamp,
                      )
                    else
                      content,
                    PositionedDirectional(
                      end: 8,
                      bottom: 4.0,
                      child: OptionalSelectionContainerDisabled(
                        isEnabled: PlatformInfos.isDesktop,
                        child: Text.rich(
                          WidgetSpan(
                            child: MessageTime(
                              timelineOverlayMessage: timelineOverlay,
                              event: event,
                              showSeenIcon: event.isOwnMessage,
                              timeline: timeline,
                              room: event.room,
                              onRetryTextMessage: onRetryTextMessage,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                if (!hasTimeBelow &&
                    !event.isReplyEventWithAudio() &&
                    (isNeedAddNewLine ||
                        isMeeting ||
                        isTextMessageError ||
                        isContainsTagName(event) ||
                        isContainsSpecialHTMLTag(event)))
                  OptionalSelectionContainerDisabled(
                    isEnabled: PlatformInfos.isDesktop,
                    child: Visibility(
                      visible: false,
                      maintainSize: true,
                      maintainAnimation: true,
                      maintainState: true,
                      child: Text.rich(
                        WidgetSpan(
                          child: MessageTime(
                            timelineOverlayMessage: timelineOverlay,
                            event: event,
                            showSeenIcon: event.isOwnMessage,
                            timeline: timeline,
                            room: event.room,
                            onRetryTextMessage: onRetryTextMessage,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}
