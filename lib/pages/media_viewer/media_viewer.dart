import 'dart:async';

import 'package:twake_chat/pages/media_viewer/gallery_preload.dart';
import 'package:twake_chat/pages/media_viewer/media_viewer_view.dart';
import 'package:twake_chat/utils/image_zoom_scope.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/event_extension.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:matrix/matrix.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:twake_chat/providers/matrix_client_provider.dart';

class MediaViewer extends ConsumerStatefulWidget {
  const MediaViewer({super.key, required this.event});

  final Event event;

  @override
  ConsumerState<MediaViewer> createState() => MediaViewerController();
}

class MediaViewerController extends ConsumerState<MediaViewer> {
  List<Event> mediaEvents = [];
  String? forwardToken;
  String? backwardToken;
  final Set<Direction> loadingMoreDirections = {};
  ScrollPhysics? scrollPhysics;
  late final PageController pageController;

  /// Width of a thumbnail with its separator.
  static const thumbnailExtent = 46.0;
  final thumbnailController = ScrollController();
  final currentPage = ValueNotifier<int>(0);
  final showAppBarAndPreview = ValueNotifier<bool>(true);

  Client? get client {
    if (!mounted) return null;

    return ref.read(matrixClientProvider);
  }

  bool get noTokenAvailable => forwardToken == null && backwardToken == null;

  Future<void> initMediaEvents() async {
    final event = widget.event;
    final room = event.room;
    final mustDecrypt = room.encrypted && client?.encryptionEnabled == true;
    try {
      EventContext? initialEventContext;
      try {
        initialEventContext = await client?.getEventContext(
          room.id,
          event.eventId,
          limit: 100,
        );
      } catch (e) {
        Logs().e('initMediaEvents: Error getting event context', e);
      }
      if (initialEventContext == null) return;
      List<Event> initialMediaEvents = [
        ...(initialEventContext.eventsAfter?.reversed.toList() ?? []),
        if (initialEventContext.event != null) initialEventContext.event!,
        ...(initialEventContext.eventsBefore ?? []),
      ].map((matrixEvent) => Event.fromMatrixEvent(matrixEvent, room)).toList();
      if (mustDecrypt) {
        initialMediaEvents = await decryptEvents(initialMediaEvents);
      }
      initialMediaEvents = initialMediaEvents.mediaEventsOnly;
      int loadMoreCount = 0;
      forwardToken = initialEventContext.end;
      backwardToken = initialEventContext.start;

      while (initialMediaEvents.length < 7 &&
          loadMoreCount < 10 &&
          !noTokenAvailable) {
        loadMoreCount++;
        final expandResult = await expandEvents(
          forwardToken: forwardToken,
          backwardToken: backwardToken,
        );
        // A failed request is not the end of the history: the tokens stay.
        if (expandResult.forward == null && expandResult.backward == null) {
          break;
        }
        if (expandResult.forward != null) {
          forwardToken = _nextToken(forwardToken, expandResult.forward!.end);
        }
        if (expandResult.backward != null) {
          backwardToken = _nextToken(backwardToken, expandResult.backward!.end);
        }
        List<Event> forwardEvents =
            expandResult.forward?.chunk
                .map((e) => Event.fromMatrixEvent(e, room))
                .toList() ??
            [];
        List<Event> backwardEvents =
            expandResult.backward?.chunk
                .map((e) => Event.fromMatrixEvent(e, room))
                .toList() ??
            [];
        if (mustDecrypt) {
          final decrypted = await Future.wait([
            decryptEvents(forwardEvents),
            decryptEvents(backwardEvents),
          ]);
          forwardEvents = decrypted[0];
          backwardEvents = decrypted[1];
        }
        initialMediaEvents = [
          ...forwardEvents.mediaEventsOnly.reversed,
          ...initialMediaEvents,
          ...backwardEvents.mediaEventsOnly,
        ];
      }

      if (!mounted) return;
      setState(() {
        mediaEvents = initialMediaEvents;
      });
      final page = mediaEvents.indexWhere(
        (event) => event.eventId == widget.event.eventId,
      );
      currentPage.value = page;
      // The listener says nothing when the gallery opens on page 0.
      _preload();
      // Jump once the PageView holds every page: a jump before that is
      // corrected silently and the PageView never reports later changes back.
      // The preload may have moved the photo since: read the page again.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && pageController.hasClients) {
          pageController.jumpToPage(currentPage.value);
        }
      });
    } catch (e) {
      Logs().e('init media events error', e);
      return;
    }
  }

  Future<List<Event>> decryptEvents(List<Event> events) async {
    if (client?.encryption == null) return events;

    return await Future.wait(
      events.map((event) async {
        try {
          if (event.type != EventTypes.Encrypted) {
            return event;
          }

          return await client!.encryption!.decryptRoomEvent(event);
        } catch (e) {
          Logs().e('Error decrypting event id ${event.eventId}', e);
          return event;
        }
      }),
    );
  }

  Future<({GetRoomEventsResponse? backward, GetRoomEventsResponse? forward})>
  expandEvents({String? backwardToken, String? forwardToken}) async {
    if (client == null) return (backward: null, forward: null);

    final roomId = widget.event.room.id;
    try {
      final result = await Future.wait([
        if (backwardToken != null)
          client!.getRoomEvents(
            roomId,
            Direction.b,
            limit: 10,
            from: backwardToken,
          ),
        if (forwardToken != null)
          client!.getRoomEvents(
            roomId,
            Direction.f,
            limit: 10,
            from: forwardToken,
          ),
      ]);
      return (
        backward: result.where((e) => e.start == backwardToken).firstOrNull,
        forward: result.where((e) => e.start == forwardToken).firstOrNull,
      );
    } catch (e) {
      Logs().e('expand events error', e);
      return (backward: null, forward: null);
    }
  }

  /// A server that gives the same token again has nothing more: asking again
  /// would never end.
  String? _nextToken(String? requested, String? returned) =>
      returned == requested ? null : returned;

  /// A load stops after this many pages without any media; the next page
  /// change goes on from there.
  static const _maxPagesPerLoad = 11;

  Future<void> loadMore(Direction direction) async {
    if (!mounted || !loadingMoreDirections.add(direction)) return;
    var added = 0;
    try {
      for (var i = 0; i < _maxPagesPerLoad && added == 0; i++) {
        final count = await _loadPage(direction);
        if (count == null) break;
        added = count;
      }
    } finally {
      loadingMoreDirections.remove(direction);
    }
    if (!mounted) return;
    setState(() {});
    // A load can bring a single media: refill until the margin is met.
    if (added > 0 && _directionsToPreload().contains(direction)) {
      unawaited(loadMore(direction));
    }
  }

  /// The number of media the next page added, or null when there is no page to
  /// read: end of the history, failed request or closed viewer.
  Future<int?> _loadPage(Direction direction) async {
    final isOlder = direction == Direction.b;
    final token = isOlder ? backwardToken : forwardToken;
    if (!mounted || token == null) return null;
    final room = widget.event.room;
    final mustDecrypt = room.encrypted && client?.encryptionEnabled == true;
    final result = await expandEvents(
      backwardToken: isOlder ? token : null,
      forwardToken: isOlder ? null : token,
    );
    final response = isOlder ? result.backward : result.forward;
    if (!mounted || response == null) return null;
    var events = response.chunk
        .map((e) => Event.fromMatrixEvent(e, room))
        .toList();
    if (mustDecrypt) events = await decryptEvents(events);
    if (!mounted) return null;
    events = events.mediaEventsOnly;
    if (isOlder) {
      backwardToken = _nextToken(token, response.end);
      mediaEvents = [...mediaEvents, ...events];
    } else {
      forwardToken = _nextToken(token, response.end);
      _prependMedia(events.reversed.toList());
    }
    return events.length;
  }

  /// Prepending shifts the indexes: the shown media and the thumbnails keep
  /// their place.
  void _prependMedia(List<Event> events) {
    if (events.isEmpty) return;
    if (thumbnailController.hasClients) {
      thumbnailController.position.correctBy(events.length * thumbnailExtent);
    }
    setState(() => mediaEvents = [...events, ...mediaEvents]);
    _showEvent(_shownEventId);
  }

  bool _restoringPage = false;

  void _showEvent(String? eventId) {
    final index = mediaEvents.indexWhere((e) => e.eventId == eventId);
    if (index < 0 || index == currentPage.value) return;
    // The longer list is not laid out yet, so the jump reports a page clamped
    // to the old one.
    _restoringPage = true;
    if (pageController.hasClients) pageController.jumpToPage(index);
    currentPage.value = index;
    _restoringPage = false;
  }

  void onPageChanged(int page) {
    if (!_restoringPage) currentPage.value = page;
  }

  void pageChangedListener() {
    if (currentPage.value == -1 || _restoringPage) return;

    final event = mediaEvents[currentPage.value];
    // Photos added in front move the same photo to a new index.
    if (event.eventId != _shownEventId) {
      _shownEventId = event.eventId;
      _resetImageZoom();
    }

    if (event.messageType == MessageTypes.Video) {
      showAppBarAndPreview.value = true;
    }

    _preload();
  }

  void _preload() => _directionsToPreload().forEach(loadMore);

  Set<Direction> _directionsToPreload() {
    final ends = galleryPreloadDirections(
      page: currentPage.value,
      length: mediaEvents.length,
    );
    return {if (ends.newer) Direction.f, if (ends.older) Direction.b};
  }

  String? _shownEventId;
  bool _isImageZoomed = false;
  bool _isPinching = false;
  bool _pageScrollLocked = false;

  void onPinchChanged(bool pinching) {
    _isPinching = pinching;
    _updatePageScrollLock();
  }

  void onImageZoomChanged(bool isZoomed) {
    _isImageZoomed = isZoomed;
    _updatePageScrollLock();
  }

  void _resetImageZoom() {
    if (context.mounted) {
      ImageZoomScope.maybeOf(context)?.value = false;
    }
    _isImageZoomed = false;
    _updatePageScrollLock();
  }

  void _updatePageScrollLock() {
    final shouldLock = _isImageZoomed || _isPinching;
    if (shouldLock == _pageScrollLocked) return;
    setState(() {
      _pageScrollLocked = shouldLock;
      scrollPhysics = shouldLock ? const NeverScrollableScrollPhysics() : null;
    });
  }

  @override
  void initState() {
    super.initState();
    mediaEvents = [widget.event];
    _shownEventId = widget.event.eventId;
    pageController = PageController();
    currentPage.addListener(pageChangedListener);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      initMediaEvents();
    });
  }

  @override
  void dispose() {
    pageController.dispose();
    thumbnailController.dispose();
    currentPage.removeListener(pageChangedListener);
    currentPage.dispose();
    showAppBarAndPreview.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MediaViewerView(controller: this);
  }
}

extension _ListEventExtension on List<Event> {
  List<Event> get mediaEventsOnly => where((e) => e.isVideoOrImage).toList();
}
