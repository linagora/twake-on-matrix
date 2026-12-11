part of 'chat.dart';

/// Parameters for one jump-to-event attempt (generation supersedes older ones).
class ChatJumpRequest extends Equatable {
  const ChatJumpRequest({
    required this.eventId,
    String? requestedEventId,
    required this.generation,
    required this.highlight,
    this.allowContextualReload = true,
  }) : requestedEventId = requestedEventId ?? eventId;

  /// The row to reveal and tint.
  final String eventId;

  /// The event the caller asked for (the URL `?event=`). It differs from
  /// [eventId] for a hidden album image, drawn by its leader's row; the URL
  /// claim and pending-jump bookkeeping key on it.
  final String requestedEventId;
  final int generation;
  final bool highlight;

  /// When false, stay on the live timeline even if it is large.
  ///
  /// Used by unread-divider scroll (`_initUnreadLocation`): a contextual
  /// `eventContextId` reload sets `allowNewEvent=false`, which breaks
  /// `_isAtLiveBottom` / mark-as-read after the user returns to the bottom.
  final bool allowContextualReload;

  @override
  List<Object?> get props => [
    eventId,
    requestedEventId,
    generation,
    highlight,
    allowContextualReload,
  ];
}

/// The key of the row that shows [eventId]: rows are built with
/// `GlobalObjectKey(event.eventId)`, and [GlobalObjectKey] compares with
/// `identical`, so an equal id from elsewhere (a link, a URL query) is swapped
/// for the timeline's own string. Unknown ids are kept as they are.
GlobalObjectKey messageRowKey(String eventId, Iterable<Event> events) =>
    GlobalObjectKey(
      events.firstWhereOrNull((event) => event.eventId == eventId)?.eventId ??
          eventId,
    );

/// The scroll offset that centers [item]. Taken from the layout: while the
/// item's sliver is wholly off screen, `localToGlobal` stays pinned to the
/// viewport edge whatever the scroll offset.
double offsetToCenter(RenderBox item, ScrollPosition position) =>
    _offsetToReveal(item, position, 0.5);

double offsetToTop(RenderBox item, ScrollPosition position) =>
    _offsetToReveal(item, position, 0);

double _offsetToReveal(
  RenderBox item,
  ScrollPosition position,
  double alignment,
) {
  final viewport = RenderAbstractViewport.of(item);
  // getOffsetToReveal leaves out the anchor of a center-anchored viewport.
  final anchorShift = viewport is RenderViewport
      ? viewport.anchor * position.viewportDimension
      : 0.0;
  return (viewport.getOffsetToReveal(item, alignment).offset + anchorShift)
      .clamp(position.minScrollExtent, position.maxScrollExtent);
}

/// The oldest event after [fullyRead] that someone else sent and that the
/// list builds as a row. [events] is newest first, like `Timeline.events`.
String? firstUnreadReceivedEventId(
  List<Event> events, {
  required String fullyRead,
  required String? userId,
}) {
  if (fullyRead.isEmpty) return null;
  final fullyReadIndex = events.indexWhere(
    (event) => event.eventId == fullyRead,
  );
  if (fullyReadIndex <= 0) return null;
  return events
      .getRange(0, fullyReadIndex)
      .lastWhereOrNull(
        (event) => event.senderId != userId && event.isVisibleInGui,
      )
      ?.eventId;
}

/// Where the row of [rowContext] sits in the scroll viewport, or null while
/// it is not rendered: not mounted, not laid out, or kept alive off screen,
/// where `localToGlobal` gives NaN (#3222).
Rect? renderedRowRect(ScrollController controller, BuildContext? rowContext) {
  final row = rowContext?.findRenderObject();
  if (row is! RenderBox || !row.hasSize || !controller.hasClients) return null;
  final viewport = controller.position.context.notificationContext
      ?.findRenderObject();
  if (viewport is! RenderBox) return null;
  final topLeft = row.localToGlobal(Offset.zero, ancestor: viewport);
  return topLeft.dy.isFinite ? topLeft & row.size : null;
}

/// Puts the row of [rowContext] at the top of the viewport, without animation.
bool jumpToRowTop(ScrollController controller, BuildContext? rowContext) {
  final item = rowContext?.findRenderObject();
  if (item is! RenderBox || !item.hasSize || !controller.hasClients) {
    return false;
  }
  final offset = offsetToTop(item, controller.position);
  if (!offset.isFinite) return false;
  controller.jumpTo(offset);
  return true;
}

/// `animateTo` completes before its last frame is laid out: wait for it.
/// Skips a non-finite offset: the viewport asserts `correctedOffset.isFinite`.
Future<void> scrollAndLayOut(
  ScrollController controller,
  double offset, {
  required Duration duration,
  Curve curve = Curves.easeInOut,
}) async {
  if (offset.isFinite) {
    await controller.animateTo(offset, duration: duration, curve: curve);
  }
  await SchedulerBinding.instance.endOfFrame;
}

/// Scrolls the chat timeline to a target event and optionally highlights it.
///
/// Center-anchored `_top`/`_bottom` lists break naive `scrollToIndex` /
/// `ensureVisible`: the row can be built (`GlobalObjectKey` present,
/// `tagMap` hit) while `localToGlobal` is still NaN (off-screen cache).
///
/// Strategy:
/// 1. A row already on screen is centered and tinted in place.
/// 2. Otherwise load a small timeline window around the event when needed,
///    and raise [ChatController.jumpListCacheExtent] so the row builds.
/// 3. Page the viewport toward the target until the row is rendered (or a
///    scroll edge is hit), then center it.
/// 4. Highlight only once the row is actually on screen.
extension ChatScrollToEventMixin on ChatController {
  GlobalObjectKey _rowKey(String eventId) =>
      messageRowKey(eventId, timeline?.events ?? const []);

  static const int _jumpWindowMaxEvents = 60;
  static const int _maxMountFrames = 90;
  static const int _maxSeekPages = 25;

  bool _isJumpCurrent(ChatJumpRequest request) {
    return request.generation == _scrollGeneration && mounted;
  }

  void _beginProgrammaticScroll() {
    _programmaticScrollDepth++;
    _isProgrammaticScrolling = true;
  }

  void _endProgrammaticScroll() {
    _programmaticScrollDepth = (_programmaticScrollDepth - 1).clamp(0, 1 << 30);
    if (_programmaticScrollDepth == 0) {
      _isProgrammaticScrolling = false;
      // Jump may have finished while the viewport is already at the live
      // bottom (or the user scrolled there during the jump). Re-check so
      // unread badges are not stuck until the next manual scroll event.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _markLatestReadIfAtBottom();
      });
    }
  }

  int getDisplayEventIndex(int eventIndex) {
    const addedHeadItemsInChat = 1;
    return eventIndex + addedHeadItemsInChat;
  }

  /// Index matching [ChatScrollView]'s `_eventIndexMap` (timestamp desc).
  int? _visibleTimelineIndex(ChatJumpRequest request) {
    final sorted = _sortedTimelineEvents;
    if (sorted.isEmpty) return null;
    final index = sorted.indexWhere(
      (event) => event.eventId == request.eventId && event.isVisibleInGui,
    );
    return index < 0 ? null : index;
  }

  List<Event> get _sortedTimelineEvents {
    final events = timeline?.events;
    if (events == null) return const [];
    return List<Event>.from(events)
      ..sort((a, b) => b.originServerTs.compareTo(a.originServerTs));
  }

  bool get _isChatEventListReady => showsEventList;

  bool _isRowMounted(String eventId) =>
      _rowKey(_albumRowEventId(eventId)).currentContext != null;

  Rect? _renderedRect(String eventId) =>
      renderedRowRect(scrollController, _rowKey(eventId).currentContext);

  bool _isOnScreen(String eventId) {
    final rect = _renderedRect(eventId);
    return rect != null &&
        rect.bottom > 0 &&
        rect.top < scrollController.position.viewportDimension;
  }

  /// Timeline index of any rendered message.
  int? _findRenderedTimelineIndex() {
    final index = _sortedTimelineEvents.indexWhere(
      (event) =>
          renderedRowRect(
            scrollController,
            GlobalObjectKey(event.eventId).currentContext,
          ) !=
          null,
    );
    return index < 0 ? null : index;
  }

  Future<void> _rebuildAndLayOut() async {
    rebuildChatForJump();
    await SchedulerBinding.instance.endOfFrame;
    await SchedulerBinding.instance.endOfFrame;
  }

  Future<void> _reloadTimelineAroundEvent(ChatJumpRequest request) async {
    timeline?.cancelSubscriptions();
    timeline = null;
    loadTimelineFuture =
        _getTimeline(
          eventContextId: request.eventId,
          commitOnlyIfJumpGeneration: request.generation,
        ).onError((e, s) {
          Logs().e(
            'Chat::scrollToEventId(): Unable to load timeline around '
            '${request.eventId}',
            e,
            s,
          );
        });
    rebuildChatForJump();
    await loadTimelineFuture;
    if (!_isJumpCurrent(request)) return;
    // ChatEventList is gated on showsEventList. Opening-room
    // `_tryRequestHistory` may still be Loading — force Success so rows
    // (and GlobalObjectKeys) can mount for the jump. A room that could not
    // refresh keeps its banner.
    if (openingChatViewStateNotifier.value is! ViewEventListFailure) {
      _updateOpeningChatViewStateNotifier(ViewEventListSuccess());
    }
    await _rebuildAndLayOut();
  }

  Future<bool> _waitUntilRowBuilt(ChatJumpRequest request) async {
    for (var frame = 0; frame < _maxMountFrames; frame++) {
      if (!_isJumpCurrent(request)) return false;
      if (_isChatEventListReady &&
          _rowKey(request.eventId).currentContext != null) {
        return true;
      }
      if (!_isChatEventListReady && frame % 15 == 0) {
        Logs().d(
          'Chat::scrollToEventId(): [gen=${request.generation}] waiting '
          'for list (openingState='
          '${openingChatViewStateNotifier.value.runtimeType}, '
          'timelineNull=${timeline == null})',
        );
      }
      await SchedulerBinding.instance.endOfFrame;
    }
    Logs().w(
      'Chat::scrollToEventId(): [gen=${request.generation}] '
      'GlobalObjectKey missing after $_maxMountFrames frames (openingState='
      '${openingChatViewStateNotifier.value.runtimeType})',
    );
    return _rowKey(request.eventId).currentContext != null;
  }

  /// Pages the viewport toward the target until its row is rendered (or a
  /// scroll edge is hit). Index 0 = newest. History is toward
  /// [ScrollPosition.minScrollExtent] (`_handleRequestHistory`), so older
  /// targets need a lower offset.
  Future<bool> _seekUntilRendered(
    ChatJumpRequest request,
    int targetIndex,
  ) async {
    for (var i = 0; i < _maxSeekPages; i++) {
      if (_renderedRect(request.eventId) != null) return true;
      if (!_isJumpCurrent(request) || !scrollController.hasClients) {
        return false;
      }
      final position = scrollController.position;
      final nearest = _findRenderedTimelineIndex();
      // No rendered neighbor yet: move toward older history (typical after
      // contextual reload parks the viewport at the live/center edge).
      final towardOlder = nearest == null || targetIndex > nearest;
      final page = position.viewportDimension * 0.85;
      final current = scrollController.offset;
      final next = (towardOlder ? current - page : current + page).clamp(
        position.minScrollExtent,
        position.maxScrollExtent,
      );
      Logs().d(
        'Chat::scrollToEventId(): [gen=${request.generation}] seek '
        'towardOlder=$towardOlder nearest=$nearest '
        'target=$targetIndex offset $current → $next',
      );
      if ((next - current).abs() < 1) {
        Logs().w(
          'Chat::scrollToEventId(): [gen=${request.generation}] '
          'seek hit scroll edge',
        );
        break;
      }
      await scrollAndLayOut(
        scrollController,
        next,
        duration: const Duration(milliseconds: 120),
        curve: Curves.linear,
      );
    }
    return _renderedRect(request.eventId) != null;
  }

  Future<void> _tryPackageScrollFallback(
    ChatJumpRequest request,
    int targetIndex,
  ) async {
    Logs().w(
      'Chat::scrollToEventId(): [gen=${request.generation}] seek '
      'failed — trying scrollToIndex/ensureVisible fallback',
    );
    final displayIndex = getDisplayEventIndex(targetIndex);
    if (scrollController.hasClients &&
        scrollController.isIndexStateInLayoutRange(displayIndex)) {
      await scrollController.scrollToIndex(
        displayIndex,
        preferPosition: AutoScrollPosition.middle,
        duration: const Duration(milliseconds: 300),
      );
    }
    if (!_isJumpCurrent(request)) return;
    final keyContext = _rowKey(request.eventId).currentContext;
    if (keyContext == null) return;
    await Scrollable.ensureVisible(
      keyContext,
      alignment: 0.5,
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeInOut,
    );
  }

  Future<void> _centerRow(String eventId) async {
    final row = _rowKey(eventId).currentContext?.findRenderObject();
    if (row is! RenderBox || _renderedRect(eventId) == null) return;
    final offset = offsetToCenter(row, scrollController.position);
    if ((offset - scrollController.offset).abs() < 1) return;
    await scrollAndLayOut(
      scrollController,
      offset,
      duration: const Duration(milliseconds: 250),
    );
  }

  void _startHighlightIfNeeded(ChatJumpRequest request, int targetIndex) {
    if (!request.highlight) return;
    final displayIndex = getDisplayEventIndex(
      _visibleTimelineIndex(request) ?? targetIndex,
    );
    highlightedEventIdNotifier.value = request.eventId;
    // Do not await: it would keep `_isProgrammaticScrolling` true, blocking
    // same-room URL jumps (search result spam → "casino" / missed targets).
    unawaited(
      scrollController.highlight(
        displayIndex,
        highlightDuration: Duration.zero,
      ),
    );
  }

  /// Brings a mounted row on screen, centers it and tints it.
  Future<bool> _revealRow(ChatJumpRequest request, int targetIndex) async {
    final rendered = await _seekUntilRendered(request, targetIndex);
    if (!_isJumpCurrent(request)) return false;
    if (!rendered) await _tryPackageScrollFallback(request, targetIndex);
    if (!_isJumpCurrent(request)) return false;
    await _centerRow(request.eventId);
    if (!_isJumpCurrent(request)) return false;
    if (!_isOnScreen(request.eventId)) {
      Logs().w(
        'Chat::scrollToEventId(): [gen=${request.generation}] '
        'failed to bring event ${request.eventId} into viewport',
      );
      return false;
    }
    _startHighlightIfNeeded(request, targetIndex);
    Logs().d('Chat::scrollToEventId(): [gen=${request.generation}] DONE');
    return true;
  }

  Future<int?> _reloadAndResolveIndex(
    ChatJumpRequest request,
    int? index,
  ) async {
    final eventCount = timeline?.events.length ?? 0;
    final needsReload =
        index == null ||
        (request.allowContextualReload && eventCount > _jumpWindowMaxEvents);
    if (!needsReload) return index;

    // Missing from the live window and caller forbids contextual reload
    // (e.g. unread open): do not replace the live timeline.
    if (!request.allowContextualReload) {
      Logs().w(
        'Chat::scrollToEventId(): [gen=${request.generation}] event '
        '${request.eventId} not in live timeline '
        '(eventCount=$eventCount); skip contextual reload',
      );
      return null;
    }

    if (client.deletedChatOf(roomId!) != null &&
        (await _isDeletedTarget(request.eventId) || !_isJumpCurrent(request))) {
      return null;
    }

    Logs().d(
      'Chat::scrollToEventId(): [gen=${request.generation}] reloading '
      'timeline (index=$index eventCount=$eventCount)',
    );
    await _reloadTimelineAroundEvent(request);
    if (!_isJumpCurrent(request)) return null;
    return _visibleTimelineIndex(request);
  }

  Future<bool> _isDeletedTarget(String eventId) async {
    try {
      return (await room?.getEventById(eventId))?.isDeletedByUser ?? false;
    } on Exception catch (e, s) {
      Logs().w('Chat::scrollToEventId(): unable to date the target', e, s);
      return false;
    }
  }

  /// Opens an unread room on its first unread row (#2720).
  ///
  /// Must not hold `_isProgrammaticScrolling` or run a multi-page seek: that
  /// races "scroll to live bottom → mark read" (Patrol
  /// `UnreadBadgeClearsScenario`).
  void _scrollToEventInLiveTimeline(String eventId) {
    final jumped = jumpToRowTop(
      scrollController,
      _rowKey(eventId).currentContext,
    );
    Logs().d(
      'Chat::_scrollToEventInLiveTimeline(): eventId=$eventId jumped=$jumped',
    );
  }

  void _claimUrlHighlight(ChatJumpRequest request) {
    // Claim the URL highlight id up front so didUpdateWidget does not start
    // a second jump while we reload the contextual timeline.
    if (!request.highlight) return;
    _lastHighlightedEventId = request.requestedEventId;
  }

  Future<bool> _performContextualJump(ChatJumpRequest request) async {
    final index = _visibleTimelineIndex(request);
    if (index != null && _isOnScreen(request.eventId)) {
      return _revealRow(request, index);
    }

    final resolved = await _reloadAndResolveIndex(request, index);
    if (!_isJumpCurrent(request)) return false;
    if (resolved == null) {
      Logs().w(
        'Chat::scrollToEventId(): [gen=${request.generation}] Event '
        '${request.eventId} not found after timeline reload',
      );
      return false;
    }

    if (jumpCacheExtent.raiseForJump()) await _rebuildAndLayOut();
    if (!await _waitUntilRowBuilt(request)) return false;
    return _revealRow(request, resolved);
  }

  void _finishContextualJump(ChatJumpRequest request) {
    if (jumpCacheExtent.endJump(
      isLatest: request.generation == _scrollGeneration,
    )) {
      rebuildChatForJump();
    }
    _endProgrammaticScroll();
    Logs().d(
      'Chat::scrollToEventId(): [gen=${request.generation}] '
      'programmaticScrollDepth=$_programmaticScrollDepth '
      'isProgrammaticScrolling=$_isProgrammaticScrolling',
    );
  }

  void _releaseUrlHighlightClaimIfFailed(ChatJumpRequest request) {
    if (!request.highlight) return;
    if (request.generation != _scrollGeneration) return;
    if (_lastHighlightedEventId != request.requestedEventId) return;
    _lastHighlightedEventId = null;
  }

  void _clearPendingUrlJumpIfMatching(ChatJumpRequest request) {
    if (_pendingUrlJumpEventId == request.requestedEventId) {
      _pendingUrlJumpEventId = null;
    }
  }

  Future<bool> _jumpToEventWithContext(ChatJumpRequest request) async {
    Logs().d(
      'Chat::scrollToEventId(): START eventId=${request.eventId} '
      'highlight=${request.highlight} '
      'allowContextualReload=${request.allowContextualReload} '
      'generation=${request.generation}',
    );
    _claimUrlHighlight(request);
    _beginProgrammaticScroll();
    jumpCacheExtent.startJump();
    var succeeded = false;
    try {
      succeeded = await _performContextualJump(request);
    } finally {
      // Failed jump must release the URL claim so the same search result
      // can be retried (otherwise `_scheduleJumpToUrlEventIfNeeded` no-ops).
      if (!succeeded) {
        _releaseUrlHighlightClaimIfFailed(request);
      }
      _clearPendingUrlJumpIfMatching(request);
      _finishContextualJump(request);
    }
    return succeeded;
  }

  /// A hidden album image is drawn by its leader's row: jump to that row so
  /// the album is centered and tinted. Images outside the loaded timeline
  /// keep their own id, and so does every image in select mode, where each
  /// one has its own row.
  String _albumRowEventId(String eventId) {
    if (selectMode) return eventId;
    final visible = [
      for (final event in _sortedTimelineEvents)
        if (event.isVisibleInGui) event,
    ];
    return AlbumTimelineIndex(
          visible,
          breakBefore: unreadReceivedMessageLocation,
          threadRootIds: liveThreadRootIds,
        ).albumLeaderOf(eventId) ??
        eventId;
  }

  Future<bool> scrollToEventId(
    String eventId, {
    bool highlight = true,
    bool allowContextualReload = true,
  }) async {
    final outcome = await _scrollToEvent(
      eventId,
      highlight: highlight,
      allowContextualReload: allowContextualReload,
    );
    return outcome.isCurrent;
  }

  Future<bool> landOnEventId(
    String eventId, {
    required bool allowContextualReload,
  }) async {
    final outcome = await _scrollToEvent(
      eventId,
      highlight: true,
      allowContextualReload: allowContextualReload,
    );
    return outcome.landed;
  }

  Future<({bool isCurrent, bool landed})> _scrollToEvent(
    String eventId, {
    required bool highlight,
    required bool allowContextualReload,
  }) async {
    final rowEventId = _albumRowEventId(eventId);
    // Unread-divider open path: stay on the live timeline without the
    // heavy jump machinery (cacheExtent / seek / programmatic lock), and
    // without bumping the generation, which would supersede a search jump.
    // Skip physical scroll while a contextual/URL jump owns the controller.
    if (!highlight && !allowContextualReload) {
      if (_isProgrammaticScrolling) return (isCurrent: false, landed: false);
      _scrollToEventInLiveTimeline(rowEventId);
      return (isCurrent: true, landed: true);
    }

    final request = ChatJumpRequest(
      eventId: rowEventId,
      requestedEventId: eventId,
      generation: ++_scrollGeneration,
      highlight: highlight,
      allowContextualReload: allowContextualReload,
    );
    final landed = await _jumpToEventWithContext(request);
    final isCurrent = _isJumpCurrent(request);
    return (isCurrent: isCurrent, landed: landed && isCurrent);
  }

  Future<void> scrollToEventIdAndHighlight(String eventId) async {
    await scrollToEventId(eventId, highlight: true);
  }
}
