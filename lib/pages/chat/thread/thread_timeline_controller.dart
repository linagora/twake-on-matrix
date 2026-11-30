import 'dart:async';

import 'package:collection/collection.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/thread/sources/thread_room_source.dart';
import 'package:twake_chat/domain/model/thread/thread_ref.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/thread/thread_events.dart';

part 'thread_timeline_controller.g.dart';

@riverpod
class ThreadTimelineController extends _$ThreadTimelineController {
  final List<StreamSubscription<Object?>> _subscriptions = [];
  ThreadEvents? _events;
  void Function()? _syncLive;
  var _opening = 0;

  @override
  ThreadEventsView build(ThreadRef thread) {
    ref.onDispose(_close);
    return ThreadEvents.none;
  }

  Future<void> open(
    ThreadRoomSource source, {
    required ThreadPageFetcher fetchPage,
    required ThreadLiveEvents liveEvents,
    required ThreadEventHandler addToTimeline,
  }) async {
    final opening = ++_opening;
    final root = await source.loadRoot();
    if (!ref.mounted || opening != _opening) return;
    _close();
    final rootId = thread.rootEventId;
    final events = ThreadEvents(
      rootEventId: rootId,
      fetchPage: fetchPage,
      onRelation: addToTimeline,
      onChanged: _publish,
    );
    _events = events;
    _syncLive = () {
      final live = liveEvents();
      events.updateLive(
        live,
        root: live.firstWhereOrNull((e) => e.eventId == rootId) ?? root,
      );
    };
    syncLive();
    _subscriptions.addAll([
      source.redactions.listen((redaction) {
        events.applyRedaction(redaction);
        _publish();
      }),
      source.sessionKeys.listen(
        (sessionId) =>
            unawaited(_decryptPageReplies(source, sessionId, addToTimeline)),
      ),
    ]);
    await events.ready;
  }

  void syncLive() {
    _syncLive?.call();
    _publish();
  }

  Future<void> loadMore() => _events?.loadMore() ?? Future.value();

  Future<void> _decryptPageReplies(
    ThreadRoomSource source,
    String sessionId,
    ThreadEventHandler addToTimeline,
  ) async {
    final events = _events;
    if (events == null) return;
    for (final reply in events.undecryptedPageReplies.toList()) {
      if (reply.content['session_id'] != sessionId) continue;
      final decrypted = await source.decrypt(reply);
      if (!ref.mounted) return;
      if (decrypted == null) continue;
      events.replaceEvent(decrypted);
      addToTimeline(decrypted);
    }
    _publish();
  }

  void _publish() {
    final events = _events;
    if (events == null) return;
    state = events.view;
  }

  void _close() {
    for (final subscription in _subscriptions) {
      unawaited(subscription.cancel());
    }
    _subscriptions.clear();
    _events = null;
    _syncLive = null;
  }
}
