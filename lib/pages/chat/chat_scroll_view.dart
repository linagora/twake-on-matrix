import 'package:twake_chat/config/themes.dart';
import 'package:twake_chat/presentation/widget_keys/widget_keys.dart';
import 'package:twake_chat/pages/chat/chat.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/album_timeline_index.dart';
import 'package:twake_chat/pages/chat/chat_event_list_item.dart';
import 'package:twake_chat/pages/chat/older_chat_link/older_chat_link.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/event_list_extension.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart' show setEquals;
import 'package:flutter/material.dart';
import 'package:inview_notifier_list/inview_notifier_list.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:matrix/matrix.dart';

class ChatScrollView extends StatefulWidget {
  const ChatScrollView({
    super.key,
    required this.events,
    required this.controller,
    required this.constraints,
    this.readersByEvent = const {},
  });

  final List<Event> events;
  final ChatController controller;
  final BoxConstraints constraints;

  /// Who stopped reading at each own message, computed once per update of the
  /// chat: a bubble looks its readers up.
  final Map<String, List<User>> readersByEvent;

  @override
  State<ChatScrollView> createState() => _ChatScrollViewState();
}

class _ChatScrollViewState extends State<ChatScrollView> {
  final _top = <Event>[], _bottom = <Event>[];

  ChatController get controller => widget.controller;
  bool _wasRequestingFuture = false;
  List<Event> _currentEvents = [];
  late Map<String, int> _eventIndexMap;
  List<Event> _visibleEvents = const [];
  AlbumTimelineIndex _albums = AlbumTimelineIndex(const []);
  String? _albumBreak;
  Set<String> _albumThreadRoots = const {};
  // Reused while the items are unchanged, so a height-only relayout (the
  // keyboard opening) does not rebuild every visible message on each frame.
  SliverChildBuilderDelegate? _bottomDelegate, _topDelegate;

  @override
  void initState() {
    super.initState();
    _currentEvents = List<Event>.from(widget.events)
      ..sort(compareEventsNewestFirst);
    _indexEvents();
    _bottom.addAll(_currentEvents);
  }

  @override
  void didUpdateWidget(ChatScrollView oldWidget) {
    super.didUpdateWidget(oldWidget);

    // Track the previous requestingFuture state
    final currentIsRequestingFuture =
        controller.timeline?.isRequestingFuture ?? false;
    final wasRequestingFutureBeforeUpdate = _wasRequestingFuture;
    _wasRequestingFuture = currentIsRequestingFuture;

    if (widget.events == oldWidget.events) {
      // The first unread can be found after the events: regroup at it.
      if (_albumBreak != controller.unreadReceivedMessageLocation ||
          !setEquals(_albumThreadRoots, controller.liveThreadRootIds)) {
        _indexEvents();
        _dropItemDelegates();
      } else if (widget.constraints.maxWidth !=
          oldWidget.constraints.maxWidth) {
        _dropItemDelegates();
      }
      return;
    }

    final newEvents = List<Event>.from(widget.events)
      ..sort(compareEventsNewestFirst);

    // Use the extension to sync event lists
    final result = EventListExtension.syncEventLists(
      oldEvents: _currentEvents,
      newEvents: newEvents,
      currentTop: _top,
      currentBottom: _bottom,
      wasRequestingFuture: wasRequestingFutureBeforeUpdate,
    );

    // Update the current events
    _currentEvents = newEvents;
    _indexEvents();

    // Update the lists
    _top
      ..clear()
      ..addAll(result.top);
    _bottom
      ..clear()
      ..addAll(result.bottom);
    _dropItemDelegates();

    // Scroll to bottom if needed
    if (result.shouldScrollToBottom) {
      _scrollToBottom();
    } else if (result.hasNewEvents) {
      // New events arrived but we're not auto-scrolling (e.g. message from
      // others). Snapshot whether we're at the bottom NOW (before layout adds
      // the new message and grows maxScrollExtent), then act after layout.
      final wasAtBottom = _isAtBottom;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        if (!controller.scrollController.hasClients) return;
        if (wasAtBottom) {
          // User was pinned to the bottom — scroll to reveal the new message.
          controller.scrollController.jumpTo(
            controller.scrollController.position.maxScrollExtent,
          );
          controller.showScrollDownButtonNotifier.value = false;
        } else {
          controller.showScrollDownButtonNotifier.value = true;
        }
      });
    }
  }

  /// Scrolls to the bottom of the chat to show new messages.
  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (!controller.scrollController.hasClients) return;

      controller.scrollController.jumpTo(
        controller.scrollController.position.maxScrollExtent,
      );
      controller.showScrollDownButtonNotifier.value = false;
    });
  }

  bool get _isAtBottom =>
      controller.scrollController.hasClients &&
      (controller.scrollController.position.maxScrollExtent -
              controller.scrollController.position.pixels) <=
          2.0;

  bool _keepPinnedWhenContentGrows(SizeChangedLayoutNotification _) {
    if (_isAtBottom) _scrollToBottom();
    return false;
  }

  void _dropItemDelegates() {
    _bottomDelegate = null;
    _topDelegate = null;
  }

  void _indexEvents() {
    _eventIndexMap = {
      for (var i = 0; i < _currentEvents.length; i++)
        _currentEvents[i].eventId: i,
    };
    _visibleEvents = [
      for (final event in _currentEvents)
        if (controller.isEventVisible(event)) event,
    ];
    _albumBreak = controller.unreadReceivedMessageLocation;
    _albumThreadRoots = controller.liveThreadRootIds;
    _albums = AlbumTimelineIndex(
      _visibleEvents,
      breakBefore: _albumBreak,
      threadRootIds: _albumThreadRoots,
    );
  }

  @override
  Widget build(BuildContext context) {
    final centerKey = ChatKeys.eventListCenter.valueKey;
    final horizontalPadding = TwakeThemes.isColumnMode(context)
        ? LinagoraSpacing.base * 2
        : 0.0;
    final horizontalPaddingInsets = EdgeInsets.symmetric(
      horizontal: horizontalPadding,
    );

    final scrollView = InViewNotifierCustomScrollView(
      isInViewPortCondition: controller.isInViewPortCondition,
      center: centerKey,
      anchor: 1,
      // Raised during jump-to-event so off-cache rows mount AutoScrollTags
      // before layout-aware reveal (see chat_scroll_to_event_mixin.dart).
      cacheExtent: controller.jumpListCacheExtent,
      controller: controller.scrollController,
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      slivers: [
        SliverPadding(
          padding: horizontalPaddingInsets,
          sliver: SliverList(
            delegate: _bottomDelegate ??= SliverChildBuilderDelegate((
              context,
              index,
            ) {
              if (index == _bottom.length) {
                if (controller.isRequestingHistory) {
                  return const Center(child: CupertinoActivityIndicator());
                }
                if (controller.canRequestHistory) {
                  return Center(
                    child: IconButton(
                      onPressed: controller.requestHistory,
                      icon: const Icon(Icons.refresh_outlined),
                    ),
                  );
                }
                final olderChatRoomId = controller.olderChatRoomId;
                if (olderChatRoomId != null) {
                  return OlderChatLink(
                    onOpen: () =>
                        controller.openOlderChatAction(olderChatRoomId),
                  );
                }
                return const SizedBox.shrink();
              }
              final currentEvent = _bottom[index];
              final currentEventIndex =
                  _eventIndexMap[currentEvent.eventId] ?? -1;

              // If event is not in _currentEvents anymore, skip rendering it
              if (currentEventIndex == -1) {
                return const SizedBox.shrink();
              }

              final previousEvent = _albums.newerNeighbour(currentEvent);
              final nextEvent = _albums.olderNeighbour(currentEvent);
              return ChatEventListItem(
                event: currentEvent,
                index: currentEventIndex + 1,
                controller: controller,
                constraints: widget.constraints,
                previousEvent: previousEvent,
                nextEvent: nextEvent,
                albumMembers: _albums.albumLedBy(currentEvent.eventId),
                hiddenAlbumMember: _albums.isHiddenMember(currentEvent.eventId),
                readers:
                    widget.readersByEvent[currentEvent.eventId] ?? const [],
              );
            }, childCount: _bottom.length + 1),
          ),
        ),
        SliverPadding(
          key: centerKey,
          padding: horizontalPaddingInsets,
          sliver: SliverList(
            delegate: _topDelegate ??= SliverChildBuilderDelegate((
              context,
              index,
            ) {
              if (index == _top.length) {
                if (controller.timeline!.isRequestingFuture) {
                  return const Center(child: CupertinoActivityIndicator());
                }
                if (controller.timeline!.canRequestFuture) {
                  return Center(
                    child: IconButton(
                      onPressed: controller.requestFuture,
                      icon: const Icon(Icons.refresh_outlined),
                    ),
                  );
                }
                return const SizedBox.shrink();
              }
              final currentEvent = _top[index];
              final currentEventIndex =
                  _eventIndexMap[currentEvent.eventId] ?? -1;

              // If event is not in _currentEvents anymore, skip rendering it
              if (currentEventIndex == -1) {
                return const SizedBox.shrink();
              }

              final previousEvent = _albums.newerNeighbour(currentEvent);
              final nextEvent = _albums.olderNeighbour(currentEvent);
              return ChatEventListItem(
                event: currentEvent,
                index: currentEventIndex + 1,
                controller: controller,
                constraints: widget.constraints,
                previousEvent: previousEvent,
                nextEvent: nextEvent,
                albumMembers: _albums.albumLedBy(currentEvent.eventId),
                hiddenAlbumMember: _albums.isHiddenMember(currentEvent.eventId),
                readers:
                    widget.readersByEvent[currentEvent.eventId] ?? const [],
              );
            }, childCount: _top.length + 1),
          ),
        ),
      ],
    );
    return NotificationListener<SizeChangedLayoutNotification>(
      onNotification: _keepPinnedWhenContentGrows,
      child: scrollView,
    );
  }
}
