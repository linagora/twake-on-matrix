import 'package:scroll_to_index/scroll_to_index.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/chat/chat_view_body_style.dart';
import 'package:twake_chat/pages/chat/events/message/message.dart';
import 'package:twake_chat/pages/chat/events/message/message_selected_widget.dart';
import 'package:twake_chat/pages/chat/events/message/message_style.dart';
import 'package:twake_chat/pages/chat/events/message/multi_platform_message_container.dart';
import 'package:twake_chat/pages/chat/events/message/swipeable_message.dart';
import 'package:twake_chat/pages/chat/optional_gesture_detector.dart';
import 'package:twake_chat/pages/chat/optional_padding.dart';
import 'package:twake_chat/utils/extension/event_status_custom_extension.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/event_extension.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/matrix_locals.dart';
import 'package:flutter/material.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:matrix/matrix.dart';

class MessageContainer extends StatelessWidget {
  final Event event;
  final Widget row;
  final bool selected;
  final bool selectMode;
  final ValueNotifier<String?>? highlightedEventIdNotifier;
  final OnHover? onHover;
  final OnSwipe? onSwipe;
  final OnSelect? onSelect;
  final VoidCallback? hideKeyboardChatScreen;
  final AutoScrollController? autoScrollController;
  final int? scrollIndex;

  const MessageContainer({
    super.key,
    required this.event,
    required this.row,
    required this.selected,
    required this.selectMode,
    this.highlightedEventIdNotifier,
    this.onHover,
    this.onSwipe,
    this.onSelect,
    this.hideKeyboardChatScreen,
    this.autoScrollController,
    this.scrollIndex,
  });

  @override
  Widget build(BuildContext context) {
    final container = MultiPlatformsMessageContainer(
      onTap: hideKeyboardChatScreen,
      onHover: (hover) {
        if (event.status.isAvailable || event.status.isError) {
          onHover?.call(hover, event);
        }
      },
      child: Container(
        constraints: BoxConstraints(
          maxWidth: ChatViewBodyStyle.chatScreenMaxWidth,
        ),
        alignment: Alignment.bottomCenter,
        child: SwipeableMessage(
          event: event,
          onSwipe: onSwipe,
          child: _SelectableSemantics(
            event: event,
            selected: selected,
            isEnabled: selectMode && event.status.isAvailable,
            onSelect: () => onSelect!(event),
            child: OptionalGestureDetector(
              onLongPress: () => onSelect!(event),
              onTap: () => onSelect!(event),
              isEnabled: selectMode && event.status.isAvailable,
              child: OptionalPadding(
                padding: EdgeInsetsDirectional.only(
                  end:
                      event.isOwnMessage ||
                          Message.responsiveUtils.isDesktop(context)
                      ? 8.0
                      : 16.0,
                ),
                isEnabled: !selected,
                child: MessageSelectedWidget(
                  event: event,
                  selected: selected,
                  selectMode: selectMode,
                  child: row,
                ),
              ),
            ),
          ),
        ),
      ),
    );

    // Outer SizedBox(∞) gives the Stack a bounded width.
    // Inner SizedBox(∞) wrapping container forces it to fill that width,
    // overriding Container's tendency to shrink-wrap to its child.
    // Being non-positioned, it also determines the Stack's height.
    final highlighted = SizedBox(
      width: double.infinity,
      child: Stack(
        children: [
          Positioned.fill(
            child: _MessageBackground(
              eventId: event.eventId,
              selected: selected,
              highlightedEventIdNotifier: highlightedEventIdNotifier,
            ),
          ),
          SizedBox(width: double.infinity, child: container),
        ],
      ),
    );

    final controller = autoScrollController;
    final scrollIdx = scrollIndex;
    if (controller != null && scrollIdx != null) {
      return AutoScrollTag(
        key: ValueKey(event.eventId),
        index: scrollIdx,
        controller: controller,
        highlightColor: MessageStyle.jumpHighlightTint,
        child: highlighted,
      );
    }
    return highlighted;
  }
}

class _MessageBackground extends StatelessWidget {
  final String eventId;
  final bool selected;
  final ValueNotifier<String?>? highlightedEventIdNotifier;

  const _MessageBackground({
    required this.eventId,
    required this.selected,
    this.highlightedEventIdNotifier,
  });

  @override
  Widget build(BuildContext context) {
    if (selected) {
      return ColoredBox(color: LinagoraSysColors.material().secondaryContainer);
    }
    final highlightedEventIdNotifier = this.highlightedEventIdNotifier;
    if (highlightedEventIdNotifier == null) return const SizedBox.shrink();
    return ValueListenableBuilder<String?>(
      valueListenable: highlightedEventIdNotifier,
      builder: (context, highlightedEventId, _) => highlightedEventId == eventId
          ? ColoredBox(color: MessageStyle.jumpHighlightTint)
          : const SizedBox.shrink(),
    );
  }
}

class _SelectableSemantics extends StatelessWidget {
  final Event event;
  final bool selected;
  final bool isEnabled;
  final VoidCallback onSelect;
  final Widget child;

  const _SelectableSemantics({
    required this.event,
    required this.selected,
    required this.isEnabled,
    required this.onSelect,
    required this.child,
  });

  String? _sentenceNaming(MatrixLocalizations i18n, String sender) {
    if (event.redacted) return null;
    return switch (event.type) {
      EventTypes.Sticker => i18n.sentASticker(sender),
      PollEventContent.startType => i18n.startedAPoll(sender),
      RtcNotificationContent.eventType => i18n.incomingCallFrom(sender),
      EventTypes.Message => switch (event.messageType) {
        MessageTypes.Image => i18n.sentAPicture(sender),
        MessageTypes.File => i18n.sentAFile(sender),
        MessageTypes.Video => i18n.sentAVideo(sender),
        MessageTypes.Location => i18n.sharedTheLocation(sender),
        MessageTypes.Sticker => i18n.sentASticker(sender),
        MessageTypes.Audio
            when event.content.tryGetMap('org.matrix.msc3245.voice') == null =>
          i18n.sentAnAudio(sender),
        _ => null,
      },
      _ => null,
    };
  }

  @override
  Widget build(BuildContext context) {
    if (!isEnabled) return child;
    final l10n = L10n.of(context);
    final i18n = l10n == null
        ? const MatrixDefaultLocalizations()
        : MatrixLocals(l10n);
    final sender =
        (event.room
                    .getState(EventTypes.RoomMember, event.senderId)
                    ?.asUser(event.room) ??
                User(event.senderId, room: event.room))
            .calcDisplayname(i18n: i18n);
    final label =
        _sentenceNaming(i18n, sender) ??
        '$sender: ${event.calcLocalizedBodyFallback(i18n, hideReply: true, hideEdit: true, plaintextBody: true)}';
    return Semantics(
      container: true,
      excludeSemantics: true,
      checked: selected,
      label: label,
      onTap: onSelect,
      child: child,
    );
  }
}
