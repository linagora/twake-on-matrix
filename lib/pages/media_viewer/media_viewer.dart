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
  Direction? loadingMoreDirection;
  ScrollPhysics? scrollPhysics;
  late final PageController pageController;
  final currentPage = ValueNotifier<int>(0);
  final showAppBarAndPreview = ValueNotifier<bool>(true);

  Client? get client {
    if (!context.mounted) return null;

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
        forwardToken = _nextToken(forwardToken, expandResult.forward?.end);
        backwardToken = _nextToken(backwardToken, expandResult.backward?.end);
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

      setState(() {
        mediaEvents = initialMediaEvents;
      });
      final page = mediaEvents.indexWhere(
        (event) => event.eventId == widget.event.eventId,
      );
      currentPage.value = page;
      pageController.jumpToPage(page);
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

  final Set<Direction> _loadingDirections = {};

  String? _nextToken(String? requested, String? returned) =>
      returned == requested ? null : returned;

  void _showEvent(String? eventId) {
    final index = mediaEvents.indexWhere((e) => e.eventId == eventId);
    if (index < 0 || index == currentPage.value || !pageController.hasClients) {
      return;
    }
    // The longer list is not laid out yet, so the jump reports a page clamped
    // to the old one.
    _restoringPage = true;
    pageController.jumpToPage(index);
    _restoringPage = false;
    currentPage.value = index;
  }

  bool _restoringPage = false;

  void onPageChanged(int page) {
    if (!_restoringPage) currentPage.value = page;
  }

  Future<void> loadMore(Direction direction, {int limit = 10}) async {
    if (client == null ||
        direction == Direction.b && backwardToken == null ||
        direction == Direction.f && forwardToken == null) {
      return;
    }
    final isOutermost = limit == 10;
    if (isOutermost && !_loadingDirections.add(direction)) return;
    setState(() {
      loadingMoreDirection = direction;
    });
    final room = widget.event.room;
    final mustDecrypt = room.encrypted && client!.encryptionEnabled == true;
    final result = await expandEvents(
      backwardToken: direction == Direction.b ? backwardToken : null,
      forwardToken: direction == Direction.f ? forwardToken : null,
    );
    List<Event> loadMoreEvents = direction == Direction.b
        ? result.backward?.chunk
                  .map((e) => Event.fromMatrixEvent(e, room))
                  .toList() ??
              []
        : result.forward?.chunk
                  .map((e) => Event.fromMatrixEvent(e, room))
                  .toList() ??
              [];
    if (mustDecrypt) {
      loadMoreEvents = await decryptEvents(loadMoreEvents);
    }
    loadMoreEvents = loadMoreEvents.mediaEventsOnly;
    if (direction == Direction.b) {
      backwardToken = _nextToken(backwardToken, result.backward?.end);
      mediaEvents = [...mediaEvents, ...loadMoreEvents];
    } else {
      final visibleEventId = currentPage.value < 0
          ? null
          : mediaEvents[currentPage.value].eventId;
      setState(() {
        forwardToken = _nextToken(forwardToken, result.forward?.end);
        mediaEvents = [...loadMoreEvents.reversed, ...mediaEvents];
      });
      _showEvent(visibleEventId);
    }
    if (loadMoreEvents.isEmpty) {
      await loadMore(direction, limit: limit - 1);
    }
    loadingMoreDirection = null;
    if (isOutermost) {
      _loadingDirections.remove(direction);
      setState(() {});
    }
  }

  void pageChangedListener() {
    if (currentPage.value == -1) return;

    final event = mediaEvents[currentPage.value];
    // Photos added in front move the same photo to a new index.
    if (event.eventId != _shownEventId) {
      _shownEventId = event.eventId;
      _resetImageZoom();
    }

    if (event.messageType == MessageTypes.Video) {
      showAppBarAndPreview.value = true;
    }

    if (currentPage.value == 0) {
      loadMore(Direction.f);
    } else if (currentPage.value == mediaEvents.length - 1) {
      loadMore(Direction.b);
    }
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
