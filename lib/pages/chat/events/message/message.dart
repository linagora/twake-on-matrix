import 'dart:async';

import 'package:collection/collection.dart';
import 'package:scroll_to_index/scroll_to_index.dart';
import 'package:twake_chat/domain/matrix_events/event_type_rules.dart';
import 'package:twake_chat/di/global/get_it_initializer.dart';
import 'package:twake_chat/pages/chat/chat_horizontal_action_menu.dart';
import 'package:twake_chat/pages/chat/context_item_chat_action.dart';
import 'package:twake_chat/domain/matrix_events/call_event_types.dart';
import 'package:twake_chat/pages/call/call_screen.dart';
import 'package:twake_chat/pages/call/providers/call_ongoing_provider.dart';
import 'package:twake_chat/pages/chat/events/call_line_bubble.dart';
import 'package:twake_chat/pages/chat/events/call_started_bubble.dart';
import 'package:twake_chat/pages/chat/events/message/message_container.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/media_album_context_extension.dart';
import 'package:twake_chat/pages/chat/events/message/message_content_with_timestamp_builder.dart';
import 'package:twake_chat/pages/chat/events/message/message_style.dart';
import 'package:twake_chat/pages/chat/events/state_message.dart';
import 'package:twake_chat/pages/chat/events/verification_request_content.dart';
import 'package:twake_chat/pages/chat/optional_selection_container_disabled.dart';
import 'package:twake_chat/pages/chat/sticky_timestamp_widget.dart';
import 'package:twake_chat/domain/scribe/entities/scribe_room.dart';
import 'package:twake_chat/pages/scribe/providers/scribe_room_provider.dart';
import 'package:twake_chat/domain/model/extensions/homeserver_summary_extensions.dart';
import 'package:twake_chat/providers/drive_config_provider.dart';
import 'package:twake_chat/providers/login_homeserver_summary_provider.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/room_call_extension.dart';
import 'package:twake_chat/pages/translation/auto_translations_controller.dart';
import 'package:twake_chat/presentation/mixins/message_avatar_mixin.dart';
import 'package:twake_chat/utils/date_time_extension.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/event_extension.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/filtered_timeline_extension.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/translation/event_translation_extension.dart';
import 'package:twake_chat/utils/platform_infos.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';
import 'package:twake_chat/widgets/context_menu/context_menu_action.dart';
import 'package:twake_chat/widgets/matrix.dart';
import 'package:twake_chat/widgets/swipeable.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:twake_chat/providers/personalization/display_preferences_controller.dart';
import 'package:flutter_emoji_mart/flutter_emoji_mart.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:inview_notifier_list/inview_notifier_list.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:matrix/matrix.dart';
import 'package:visibility_detector/visibility_detector.dart';

typedef OnMenuAction =
    Function(BuildContext, ChatHorizontalActionMenu, Event, TapDownDetails);

typedef OnToggleEmojiReactionAction =
    Future<void> Function(String emoji, Event event);

typedef OnRemoveEmojiReactionAction = void Function(String emoji, Event event);

typedef OnPickEmojiReactionAction = void Function();

typedef OnSwipe = void Function(SwipeDirection);

typedef OnHover = void Function(bool, Event);

typedef OnSelect = void Function(Event);

typedef OnTapAvatar = void Function(Event);

typedef OnScrollToEventId = void Function(String);

class Message extends ConsumerStatefulWidget {
  final Event event;
  final MatrixState? matrixState;
  final Event? previousEvent;
  final Event? nextEvent;
  final String? markedUnreadLocation;
  final OnSelect? onSelect;
  final OnTapAvatar? onAvatarTap;
  final OnScrollToEventId? scrollToEventId;
  final OnSwipe? onSwipe;
  final OnHover? onHover;
  final ValueNotifier<String?> isHoverNotifier;
  final ValueNotifier<String?>? highlightedEventIdNotifier;
  final bool selected;
  final Timeline timeline;

  /// Who stopped reading at this own message.
  final List<User> readers;
  final List<ContextMenuItemChatAction> listHorizontalActionMenu;
  final OnMenuAction? onMenuAction;
  final bool selectMode;
  final VoidCallback? hideKeyboardChatScreen;
  final ContextMenuBuilder? menuChildren;
  final FocusNode? focusNode;
  final double maxWidth;
  final void Function(Event)? timestampCallback;
  final void Function(Event)? onEventVisible;
  final void Function(Event)? onLongPressMessage;
  final void Function()? onDisplayEmojiReaction;
  final void Function()? onHideEmojiReaction;
  final List<ContextMenuAction> listAction;
  final OnToggleEmojiReactionAction? onToggleEmojiReaction;
  final OnPickEmojiReactionAction? onPickEmojiReaction;
  final void Function(Event)? onReply;
  final void Function(Event)? onStartThread;
  final void Function(Event)? onMoveToThread;
  final bool inThread;

  /// Card of the thread under this message, when it is a thread root.
  final Widget? threadCard;
  final void Function(Event)? onEdit;
  final void Function(BuildContext, Event)? onDelete;
  final void Function(Event)? onForward;
  final void Function(Event)? onCopy;
  final void Function(Event)? onCopyLink;
  final void Function(Event)? onReport;
  final void Function(Event)? onPin;
  final void Function(Event)? onSaveToDownload;
  final void Function(Event)? onSaveToGallery;
  final void Function(List<Event>)? onForwardAlbum;
  final void Function(List<Event>)? onSaveAlbumToGallery;
  final void Function(BuildContext, List<Event>)? onDeleteAlbum;
  final void Function(List<Event>)? onReportAlbum;
  final void Function(List<Event>)? onSelectAlbum;
  final void Function(Event caption)? onCopyAlbumCaption;
  final Future<void> Function(String emoji, List<Event> album)?
  onToggleAlbumReaction;
  final void Function(BuildContext context, Event, TapDownDetails, double)?
  onTapMoreButton;
  final Future<Category?>? recentEmojiFuture;
  final Future<void> Function(Event)? onRetryTextMessage;
  final AutoScrollController? autoScrollController;
  final int? scrollIndex;

  const Message(
    this.event, {
    this.matrixState,
    this.previousEvent,
    this.nextEvent,
    this.onSelect,
    this.onAvatarTap,
    this.onHover,
    this.scrollToEventId,
    this.onSwipe,
    this.selected = false,
    this.hideKeyboardChatScreen,
    this.selectMode = true,
    required this.timeline,
    this.readers = const [],
    required this.isHoverNotifier,
    this.highlightedEventIdNotifier,
    required this.listHorizontalActionMenu,
    required this.maxWidth,
    this.menuChildren,
    super.key,
    this.onMenuAction,
    this.markedUnreadLocation,
    this.focusNode,
    this.timestampCallback,
    this.onEventVisible,
    this.onDisplayEmojiReaction,
    this.onHideEmojiReaction,
    this.onLongPressMessage,
    required this.listAction,
    this.onToggleEmojiReaction,
    this.onPickEmojiReaction,
    this.onReply,
    this.onStartThread,
    this.onMoveToThread,
    this.inThread = false,
    this.threadCard,
    this.onEdit,
    this.onDelete,
    this.onForward,
    this.onCopy,
    this.onCopyLink,
    this.onReport,
    this.onPin,
    this.onSaveToDownload,
    this.onSaveToGallery,
    this.onForwardAlbum,
    this.onSaveAlbumToGallery,
    this.onDeleteAlbum,
    this.onReportAlbum,
    this.onSelectAlbum,
    this.onCopyAlbumCaption,
    this.onToggleAlbumReaction,
    this.onTapMoreButton,
    this.recentEmojiFuture,
    this.onRetryTextMessage,
    this.autoScrollController,
    this.scrollIndex,
  });

  /// Indicates wheither the user may use a mouse instead
  /// of touchscreen.
  static bool useMouse = false;

  static final responsiveUtils = getIt.get<ResponsiveUtils>();

  @override
  ConsumerState<Message> createState() => _MessageState();
}

class _MessageState extends ConsumerState<Message> with MessageAvatarMixin {
  InViewState? inViewState;

  final inviewNotifier = ValueNotifier(false);

  bool _halfVisible = false;

  ProviderSubscription<AsyncValue<ScribeRoom>>? _scribeRoomWait;

  @override
  void initState() {
    super.initState();
    _initialInviewState();
  }

  @override
  void dispose() {
    inViewState?.removeContext(context: context);
    inViewState?.removeListener(_inviewStateListener);
    inViewState = null;
    inviewNotifier.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(Message oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.event.eventId != widget.event.eventId) {
      inViewState?.removeContext(context: context);
      inViewState?.addContext(context: context, id: widget.event.eventId);
    }
  }

  void _initialInviewState() {
    if (!mounted) return;
    try {
      inViewState = InViewNotifierCustomScrollView.of(context);
    } catch (e) {
      Logs().e('_initialInviewState: exception:', e);
    }
    inViewState?.addListener(_inviewStateListener);
    inViewState?.addContext(context: context, id: widget.event.eventId);
  }

  void _inviewStateListener() {
    _updateInViewNotifier(inViewState?.inView(widget.event.eventId));
    if (inViewState?.inView(widget.event.eventId) == true) {
      widget.timestampCallback?.call(widget.event);
    }
  }

  void _updateInViewNotifier(bool? inView) {
    try {
      inviewNotifier.value = inView ?? inviewNotifier.value;
    } on FlutterError catch (e) {
      Logs().d('_MessageState:: _updateInViewNotifier: $e');
    }
  }

  void _onVisibilityChangedForMarkAsRead(VisibilityInfo info) {
    final currentFraction = info.visibleFraction;

    // Fire callback whenever message is >50% visible
    // The debouncer in AutoMarkAsReadMixin handles deduplication
    _halfVisible = currentFraction >= 0.5;
    if (_halfVisible) {
      widget.onEventVisible?.call(widget.event);
      _autoTranslate();
    }
  }

  void _autoTranslate() {
    if (WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) {
      return;
    }
    final message = widget.event
        .getDisplayEventWithoutEditEvent(widget.timeline)
        .translatableMessage;
    if (!message.isTranslatable) return;
    if (!ref.read(driveConfigProvider).isEnabled) return;
    final scribeRoom = scribeRoomProvider(widget.event.room.id);
    final room = ref.read(scribeRoom).value;
    if (room == null) return _autoTranslateOnceLoaded(scribeRoom);
    ref
        .read(autoTranslationsControllerProvider.notifier)
        .onVisible(room: room, message: message);
  }

  void _autoTranslateOnceLoaded(ScribeRoomProvider scribeRoom) {
    _scribeRoomWait ??= ref.listenManual(scribeRoom, (_, next) {
      if (!next.hasValue) return;
      _scribeRoomWait?.close();
      _scribeRoomWait = null;
      if (_halfVisible) _autoTranslate();
    });
  }

  // Only the newest call of the timeline may still go on.
  Widget _callStartedBubble(bool alignOwnRight) {
    final event = widget.event;
    final room = event.room;
    final newestCallId = widget.timeline.events
        .firstWhereOrNull(
          (other) => CallEventTypes.isCallNotification(other.type),
        )
        ?.eventId;
    final isOngoing =
        newestCallId == event.eventId &&
        ref.watch(callOngoingProvider(room.id));
    final tokenServiceUrl = ref.watch(
      loginHomeserverSummaryProvider.select(
        (summary) => summary?.callTokenServiceUrl,
      ),
    );
    return CallStartedBubble(
      title: event.callStartedText(L10n.of(context)!),
      isOwn: event.isOwnMessage,
      isVideo: event.content['m.call.intent'] == 'video',
      isOngoing: isOngoing,
      sentAt: event.originServerTs,
      isAlignedToEnd: event.shouldAlignOwnMessageInDifferentSide(alignOwnRight),
      onJoin: room.canJoinInAppCall(tokenServiceUrl)
          ? () => unawaited(
              CallScreen.open(
                context,
                roomId: room.id,
                title: room.getLocalizedDisplayname(),
                avatarUrl: room.avatar,
              ),
            )
          : null,
    );
  }

  @override
  Widget build(BuildContext context) {
    final displayTime =
        widget.event.type == EventTypes.RoomCreate ||
        widget.nextEvent == null ||
        !widget.event.originServerTs.sameEnvironment(
          widget.nextEvent!.originServerTs,
        );
    final callLine = widget.event.callLine;
    final isCallBubble = callLine != null || widget.event.isCallStarted;
    if (!isCallBubble &&
        !EventTypeRules.userContentTypes.contains(widget.event.type)) {
      if (widget.event.isJoinedByRoomCreator()) {
        return const SizedBox.shrink();
      }
      return OptionalSelectionContainerDisabled(
        isEnabled: PlatformInfos.isDesktop,
        child: StateMessage(widget.event),
      );
    }

    if (widget.event.type == EventTypes.Message &&
        widget.event.messageType == EventTypes.KeyVerificationRequest) {
      return OptionalSelectionContainerDisabled(
        isEnabled: PlatformInfos.isDesktop,
        child: VerificationRequestContent(
          event: widget.event,
          timeline: widget.timeline,
        ),
      );
    }

    final alignOwnRight = ref.watch(alignOwnMessagesRightProvider);
    final rowMainAxisAlignment = MessageStyle.messageAlignment(
      widget.event,
      alignOwnRight,
    );

    final hasReactionEvent = context
        .albumEventsOf(widget.event)
        .any((event) => event.hasReactionEvent(timeline: widget.timeline));
    final rowChildren = <Widget>[
      if (!widget.event.shouldAlignOwnMessageInDifferentSide(alignOwnRight))
        Padding(
          // Reactions hang below the bubble (overflowing by
          // kMessageReactionsOverlayHeight). Lift the avatar by that amount so
          // its bottom aligns with the bubble's bottom, not the reactions'.
          padding: EdgeInsets.only(
            bottom: hasReactionEvent ? kMessageReactionsOverlayHeight : 0,
          ),
          child: OptionalSelectionContainerDisabled(
            isEnabled: PlatformInfos.isDesktop,
            child: placeHolderWidget(
              widget.onAvatarTap,
              event: widget.event,
              sameSender: widget.event.isSameSenderWith(widget.previousEvent),
              context: context,
              selectMode: widget.selectMode,
            ),
          ),
        ),
      Expanded(
        child: isCallBubble
            ? Container(
                alignment: MessageStyle.messageAlignmentGeometry(
                  widget.event,
                  alignOwnRight,
                ),
                padding: MessageStyle.paddingMessageContainer(
                  displayTime,
                  context,
                  widget.nextEvent,
                  widget.event,
                  false,
                ),
                child: callLine != null
                    ? CallLineBubble(
                        line: callLine,
                        sentAt: widget.event.originServerTs,
                        isAlignedToEnd: widget.event
                            .shouldAlignOwnMessageInDifferentSide(
                              alignOwnRight,
                            ),
                      )
                    : _callStartedBubble(alignOwnRight),
              )
            : MessageContentWithTimestampBuilder(
                event: widget.event,
                matrixState: widget.matrixState,
                nextEvent: widget.nextEvent,
                previousEvent: widget.previousEvent,
                onSelect: widget.onSelect,
                scrollToEventId: widget.scrollToEventId,
                selected: widget.selected,
                selectMode: widget.selectMode,
                timeline: widget.timeline,
                readers: widget.readers,
                isHoverNotifier: widget.isHoverNotifier,
                listHorizontalActionMenu: widget.listHorizontalActionMenu,
                onMenuAction: widget.onMenuAction,
                menuChildren: widget.menuChildren,
                focusNode: widget.focusNode,
                maxWidth: widget.maxWidth,
                onDisplayEmojiReaction: widget.onDisplayEmojiReaction,
                onHideEmojiReaction: widget.onHideEmojiReaction,
                listActions: widget.listAction,
                onToggleEmojiReaction: widget.onToggleEmojiReaction,
                onPickEmojiReaction: widget.onPickEmojiReaction,
                onReply: widget.onReply,
                onStartThread: widget.onStartThread,
                onMoveToThread: widget.onMoveToThread,
                inThread: widget.inThread,
                onEdit: widget.onEdit,
                onDelete: widget.onDelete,
                onForward: widget.onForward,
                onCopy: widget.onCopy,
                onCopyLink: widget.onCopyLink,
                onReport: widget.onReport,
                onLongPressMessage: widget.onLongPressMessage,
                onPin: widget.onPin,
                saveToDownload: widget.onSaveToDownload,
                saveToGallery: widget.onSaveToGallery,
                onForwardAlbum: widget.onForwardAlbum,
                onSaveAlbumToGallery: widget.onSaveAlbumToGallery,
                onDeleteAlbum: widget.onDeleteAlbum,
                onReportAlbum: widget.onReportAlbum,
                onSelectAlbum: widget.onSelectAlbum,
                onCopyAlbumCaption: widget.onCopyAlbumCaption,
                onToggleAlbumReaction: widget.onToggleAlbumReaction,
                onTapMoreButton: widget.onTapMoreButton,
                recentEmojiFuture: widget.recentEmojiFuture,
                onRetryTextMessage: widget.onRetryTextMessage,
                threadCard: widget.threadCard,
              ),
      ),
    ];
    final row = Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      mainAxisAlignment: rowMainAxisAlignment,
      children: rowChildren,
    );
    final column = Column(
      crossAxisAlignment: MessageStyle.messageCrossAxisAlignment(
        widget.event,
        alignOwnRight,
      ),
      children: [
        ..._separators(displayTime),
        MessageContainer(
          event: widget.event,
          row: row,
          selected: !isCallBubble && widget.selected,
          selectMode: !isCallBubble && widget.selectMode,
          highlightedEventIdNotifier: widget.highlightedEventIdNotifier,
          onHover: isCallBubble ? null : widget.onHover,
          onSwipe: isCallBubble ? null : widget.onSwipe,
          onSelect: widget.onSelect,
          hideKeyboardChatScreen: widget.hideKeyboardChatScreen,
          autoScrollController: widget.autoScrollController,
          scrollIndex: widget.scrollIndex,
        ),
      ],
    );

    return VisibilityDetector(
      key: Key('visibility_${widget.event.eventId}'),
      onVisibilityChanged: _onVisibilityChangedForMarkAsRead,
      child: column,
    );
  }

  List<Widget> _separators(bool displayTime) => [
    if (displayTime)
      ValueListenableBuilder(
        valueListenable: inviewNotifier,
        builder: (context, inView, _) {
          return OptionalSelectionContainerDisabled(
            isEnabled: PlatformInfos.isDesktop,
            child: StickyTimestampWidget(
              content: !inView
                  ? widget.event.originServerTs.relativeTime(context)
                  : '',
            ),
          );
        },
      ),
    if (widget.markedUnreadLocation != null &&
        widget.markedUnreadLocation == widget.event.eventId) ...[
      Padding(
        padding: MessageStyle.paddingDividerUnreadMessage,
        child: Divider(
          height: MessageStyle.heightDivider,
          color: LinagoraStateLayer(
            LinagoraSysColors.material().surfaceTint,
          ).opacityLayer3,
        ),
      ),
      OptionalSelectionContainerDisabled(
        isEnabled: PlatformInfos.isDesktop,
        child: StickyTimestampWidget(content: L10n.of(context)!.unreadMessages),
      ),
    ],
  ];
}
