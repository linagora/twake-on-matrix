import 'dart:async';

import 'package:collection/collection.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/data/thread/datasources/thread_room_source.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/thread/thread_relation_extension.dart';

/// A page of `/relations/<root>?recurse=true&dir=b`: newest first.
typedef ThreadPage = ({List<Event> events, String? nextBatch});

typedef ThreadPageFetcher = Future<ThreadPage> Function(String? from);

typedef ThreadTimelineState = ({
  List<Event> events,
  bool isLoading,
  bool canLoadMore,
  Object? lastError,
  List<Event> relations,
});

/// The events of the thread screen. The SDK has no thread timeline: the
/// replies come from pages going up (`/relations`) completed by the live room
/// timeline, which wins when both have an event.
final class ThreadEvents {
  ThreadEvents({
    required this.rootEventId,
    required this.fetchPage,
    this.loadedRoot,
    this.onPageReply,
    this.onChanged,
  }) {
    _root = loadedRoot;
    _rebuild();
    ready = _load().then((_) {}, onError: (_) {});
  }

  final String rootEventId;

  final ThreadPageFetcher fetchPage;

  final Event? loadedRoot;

  final void Function(Event reply)? onPageReply;

  final void Function()? onChanged;

  /// Completes once the first page arrived or failed.
  late final Future<void> ready;

  final Map<String, Event> _pageReplies = {};
  final Map<String, Event> _live = {};
  final Set<String> _liveReplyIds = {};
  final Set<String> _handedRelations = {};
  final List<StreamSubscription<Object?>> _subscriptions = [];
  List<Event> _relations = const [];
  var _closed = false;
  Event? _root;
  String? _nextBatch;
  bool _canLoadMore = true;
  Future<void>? _loading;
  List<Event> _events = const [];
  Object? _lastError;

  /// Why the last page failed; null once a page succeeded.
  Object? get lastError => _lastError;

  bool get isLoading => _loading != null;

  bool get canLoadMore => _canLoadMore;

  /// Newest first, the root last.
  List<Event> get events => _events;

  List<Event> get relations => _relations;

  ThreadTimelineState get view => (
    events: _events,
    isLoading: isLoading,
    canLoadMore: _canLoadMore,
    lastError: _lastError,
    relations: _relations,
  );

  static const ThreadTimelineState none = (
    events: <Event>[],
    isLoading: false,
    canLoadMore: false,
    lastError: null,
    relations: <Event>[],
  );

  /// Fetches the next page; a call during a fetch shares it. Throws when the
  /// page fails: the next call fetches the same page again.
  Future<void> loadMore() {
    final loading = _loading;
    if (loading != null) return loading;
    if (!_canLoadMore) return Future.value();
    final load = _load();
    onChanged?.call();
    return load;
  }

  Future<void> _load() => _loading = _fetch();

  Future<void> _fetch() async {
    try {
      final page = await fetchPage(_nextBatch);
      final relations = <Event>[];
      for (final event in page.events) {
        if (event.threadRootId == rootEventId) {
          _pageReplies[event.eventId] = event;
          if (!_closed) onPageReply?.call(event);
        } else if (event.relationshipEventId != null &&
            _handedRelations.add(event.eventId)) {
          relations.add(event);
        }
      }
      if (relations.isNotEmpty) _relations = [..._relations, ...relations];
      _nextBatch = page.nextBatch;
      _canLoadMore = page.nextBatch != null;
      _lastError = null;
    } catch (e) {
      _lastError = e;
      rethrow;
    } finally {
      _loading = null;
      _rebuild();
      onChanged?.call();
    }
  }

  void listenTo(ThreadRoomSource source) {
    _subscriptions.addAll([
      source.liveEvents.listen(_showLive),
      source.redactions.listen((redaction) {
        applyRedaction(redaction);
        onChanged?.call();
      }),
      source.sessionKeys.listen(
        (sessionId) => unawaited(_decryptPageReplies(source, sessionId)),
      ),
    ]);
  }

  void close() {
    _closed = true;
    for (final subscription in _subscriptions) {
      unawaited(subscription.cancel());
    }
    _subscriptions.clear();
  }

  void _showLive(List<Event> live) {
    updateLive(
      live,
      root:
          live.firstWhereOrNull((e) => e.eventId == rootEventId) ?? loadedRoot,
    );
    onChanged?.call();
  }

  Future<void> _decryptPageReplies(
    ThreadRoomSource source,
    String sessionId,
  ) async {
    final ofSession = undecryptedPageReplies
        .where((reply) => reply.content['session_id'] == sessionId)
        .toList();
    final decrypted = <Event>[];
    for (final reply in ofSession) {
      final event = await source.decrypt(reply);
      if (_closed) return;
      if (event == null) continue;
      replaceEvent(event);
      decrypted.add(event);
    }
    if (decrypted.isEmpty) return;
    _relations = [..._relations, ...decrypted];
    onChanged?.call();
  }

  /// Takes the room timeline (any order) and the root event when known.
  void updateLive(Iterable<Event> timeline, {Event? root}) {
    _root = root;
    // The live part is the current timeline: a local echo replaced by its
    // server echo, or a cancelled reply, must not stay.
    _live.clear();
    for (final event in timeline) {
      // A redacted event lost its relation: it stays a reply once seen.
      if (event.threadRootId == rootEventId) _liveReplyIds.add(event.eventId);
      if (_liveReplyIds.contains(event.eventId) ||
          _pageReplies.containsKey(event.eventId)) {
        _live[event.eventId] = event;
      }
    }
    _rebuild();
  }

  /// A deletion seen live of a reply only known from a page.
  void applyRedaction(Event redaction) {
    final id = redaction.redacts;
    final reply = id == null ? null : _pageReplies[id];
    if (reply == null) return;
    _pageReplies[id!] = Event.fromJson(reply.toJson(), reply.room)
      ..setRedactionEvent(redaction);
    _rebuild();
  }

  /// A page reply that was not decryptable and now is.
  void replaceEvent(Event event) {
    if (event.threadRootId != rootEventId ||
        !_pageReplies.containsKey(event.eventId)) {
      return;
    }
    _pageReplies[event.eventId] = event;
    _rebuild();
  }

  /// Page replies that cannot be read yet.
  Iterable<Event> get undecryptedPageReplies =>
      _pageReplies.values.where((e) => e.type == EventTypes.Encrypted);

  void _rebuild() {
    final byId = {..._pageReplies};
    _live.forEach((id, live) {
      if (_liveReplacesPage(live, byId[id])) byId[id] = live;
    });
    final next = [
      ...byId.values.toList()
        ..sort((a, b) => b.originServerTs.compareTo(a.originServerTs)),
      ?_root,
    ];
    if (!_sameEvents(next)) _events = next;
  }

  /// A live copy that cannot be read does not hide a decrypted page copy.
  bool _liveReplacesPage(Event live, Event? page) =>
      live.type != EventTypes.Encrypted ||
      page == null ||
      page.type == EventTypes.Encrypted;

  bool _sameEvents(List<Event> next) {
    if (next.length != _events.length) return false;
    for (var i = 0; i < next.length; i++) {
      if (!identical(next[i], _events[i])) return false;
    }
    return true;
  }
}
