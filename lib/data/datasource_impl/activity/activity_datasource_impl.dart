import 'dart:async';

import 'package:async/async.dart';
import 'package:collection/collection.dart';
import 'package:flutter/foundation.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/data/datasource/activity/activity_datasource.dart';
import 'package:twake_chat/data/datasource_impl/activity/activity_missed_calls.dart';
import 'package:twake_chat/utils/activity/activity_event_extension.dart';
import 'package:twake_chat/domain/model/activity/activity_item.dart';
import 'package:twake_chat/domain/model/room/room_extension.dart';
import 'package:twake_chat/domain/model/room/room_preview_result.dart';
import 'package:twake_chat/domain/model/thread/thread_ref.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/thread/thread_resolved.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/thread/thread_summary.dart';
import 'package:twake_chat/utils/stream_extension.dart';
import 'package:twake_chat/utils/thread_unread/thread_unread_access.dart';
import 'package:twake_chat/utils/thread_unread/thread_unread_store.dart';

/// Reads the Activity tab from the sync data the client holds in memory.
class ActivityDatasourceImpl implements ActivityDatasource {
  ActivityDatasourceImpl(
    this._client, {
    required ThreadUnreadAccess? threadUnread,
    Duration changesRate = const Duration(seconds: 1),
  }) : _threadUnread = threadUnread,
       _changesRate = changesRate,
       _missedCalls = _client == null ? null : ActivityMissedCalls(_client);

  /// At most one read of the lists in this time.
  final Duration _changesRate;

  final Client? _client;

  final ThreadUnreadAccess? _threadUnread;

  final ActivityMissedCalls? _missedCalls;

  /// The root of each followed thread, once read. A root that could not be
  /// read is not kept: it is asked again at the next change.
  final Map<ThreadRef, Event?> _roots = {};
  final Set<ThreadRef> _fetching = {};

  /// The reads of a root that failed in a row, and the changes still to wait
  /// before the next read: 0, 1, 3, 7... after the n-th failure (reads at
  /// changes 1, 2, 4, 8...). A root gone or forbidden is given up.
  final Map<ThreadRef, int> _failures = {};
  final Map<ThreadRef, int> _waits = {};
  final Set<ThreadRef> _givenUp = {};
  final StreamController<void> _rootsRead = StreamController.broadcast();

  void dispose() {
    unawaited(_rootsRead.close());
    _missedCalls?.dispose();
  }

  @override
  Stream<List<ActivityItem>> watchActivity() async* {
    final client = _client;
    if (client == null) {
      yield const [];
      return;
    }
    await _loaded(client);
    yield* _changes(client)
        .asyncMap((_) => _read(client))
        .distinct(const ListEquality<ActivityItem>().equals);
  }

  @override
  Stream<int> watchUnreadMentionCount() async* {
    final client = _client;
    if (client == null) {
      yield 0;
      return;
    }
    await _loaded(client);
    yield* _changes(
      client,
    ).asyncMap((_) => _unreadMentionCount(client)).distinct();
  }

  @override
  Future<void> markRoomRead(String roomId) async {
    try {
      await _client?.getRoomById(roomId)?.markRoomAndAllThreadsRead();
    } on Exception catch (e, s) {
      Logs().w('Unable to mark the room as read', e, s);
      rethrow;
    }
  }

  /// The choices and rooms stored on the device are read: none when they
  /// cannot be.
  Future<void> _loaded(Client client) async {
    await client.accountDataLoading?.then((_) {}, onError: (_) {});
    await client.roomsLoading;
    _missedCalls?.start();
  }

  /// Now, then after each sync that changes what the lists read (as the room
  /// list does) and each change of the thread counters, choices and resolved
  /// marks, when a root has been read and when a ring ends; at most once a
  /// second, the last state always following.
  Stream<void> _changes(Client client) {
    final store = _threadUnread;
    return StreamGroup.merge([
      Stream<void>.value(null),
      client.onSync.stream.where(_changesLists),
      _rootsRead.stream,
      ?_missedCalls?.changes,
      if (store != null)
        _notifications(Listenable.merge([store, store.resolvedChanges])),
    ]).rateLimit(_changesRate);
  }

  /// A sync with account data or rooms, not one with a to-device event only.
  bool _changesLists(SyncUpdate update) {
    final rooms = update.rooms;
    final sizes = [
      update.accountData?.length,
      rooms?.join?.length,
      rooms?.invite?.length,
      rooms?.leave?.length,
    ];
    return sizes.any((size) => (size ?? 0) > 0);
  }

  Stream<void> _notifications(Listenable source) {
    final controller = StreamController<void>();
    void notify() => controller.add(null);
    controller
      ..onListen = (() => source.addListener(notify))
      ..onCancel = (() {
        source.removeListener(notify);
        return controller.close();
      });
    return controller.stream;
  }

  /// The server counts a ring that mentions the user as a mention, whether or
  /// not the call was missed: the missed calls count in its place.
  Future<int> _unreadMentionCount(Client client) async {
    final missed = await _missedCalls?.read() ?? const [];
    final mentions = client.rooms
        .where((room) => room.membership == Membership.join)
        .fold(0, (count, room) => count + room.highlightCountWithThreads);
    return missed.fold<int>(
      mentions,
      (count, room) => count + room.countCorrection,
    );
  }

  Future<List<ActivityItem>> _read(Client client) async {
    final rooms = client.rooms.where(_isUnreadRoom);
    final threads = _threadUnread?.followedThreads ?? const [];
    final items = [
      for (final room in rooms) await _unreadRoomItem(room),
      for (final thread in threads) ?await _threadItem(client, thread),
      for (final room
          in await _missedCalls?.read() ?? const <RoomMissedCalls>[])
        ...room.items,
    ];
    return items..sort((a, b) => b.time.compareTo(a.time));
  }

  bool _isUnreadRoom(Room room) {
    if (room.membership != Membership.join) return false;
    return room.isNotSpaceAndStoryRoom() && room.isUnreadWithThreads;
  }

  /// Quotes the newest message of the main timeline: a thread reply shows
  /// once, as a reply of its thread.
  Future<ActivityItem> _unreadRoomItem(Room room) async {
    final preview = await room.lastEventAvailableInPreview();
    final last = preview is RoomPreviewFound ? preview.event : null;
    final author = last?.senderFromMemoryOrFallback;
    return ActivityItem(
      kind: ActivityKind.unreadRoom,
      roomId: room.id,
      roomName: room.getLocalizedDisplayname(),
      time: last?.originServerTs ?? room.latestEventReceivedTime,
      authorName: author?.calcDisplayname() ?? '',
      authorAvatarUrl: author?.avatarUrl,
      quote: last?.activityText,
      unreadCount: room.unreadBadgeCount,
    );
  }

  /// Null while the root of the thread is being read.
  Future<ActivityItem?> _threadItem(Client client, ThreadRef thread) async {
    final room = client.getRoomById(thread.roomId);
    if (room == null || room.membership != Membership.join) return null;
    if (!_roots.containsKey(thread)) {
      _readRootOrWait(thread);
      return null;
    }
    final root = _roots[thread];
    if (root == null) return null;
    final store = _threadUnread;
    final live = store?.latestReplyOf(thread);
    final summary = ThreadSummary.fromRoot(root, liveEvents: [?live]);
    final last = summary?.lastReply;
    if (summary == null || last == null) return null;
    final decrypted = await last.decryptedBy(client);
    final author = decrypted.senderFromMemoryOrFallback;
    return ActivityItem(
      kind: ActivityKind.reply,
      roomId: room.id,
      roomName: room.getLocalizedDisplayname(),
      time: last.originServerTs,
      authorName: author.calcDisplayname(),
      authorAvatarUrl: author.avatarUrl,
      quote: identical(decrypted, last)
          ? summary.lastReplyText
          : decrypted.activityText,
      unreadCount: store?.unreadCount(thread) ?? 0,
      eventId: last.eventId,
      threadRootId: thread.rootEventId,
      threadTitle: (await root.decryptedBy(client)).activityText,
      isResolved: room.isThreadResolved(thread.rootEventId),
    );
  }

  void _readRootOrWait(ThreadRef thread) {
    if (_givenUp.contains(thread)) return;
    final wait = _waits[thread] ?? 0;
    if (wait > 0) {
      _waits[thread] = wait - 1;
    } else {
      unawaited(_fetchRoot(thread));
    }
  }

  /// Gone (404) or forbidden (403): asking again changes nothing.
  bool _isFinal(Object error) =>
      error is MatrixException &&
      (error.error == MatrixError.M_NOT_FOUND ||
          error.error == MatrixError.M_FORBIDDEN ||
          error.response?.statusCode == 404 ||
          error.response?.statusCode == 403);

  /// Reads the root of the thread; with no reply of the session known, the
  /// server gives its thread aggregate. A failure is logged and not kept: it is asked again after a backoff counted in changes, unless it is final.
  Future<void> _fetchRoot(ThreadRef thread) async {
    final store = _threadUnread;
    if (store == null || !_fetching.add(thread)) return;
    try {
      _roots[thread] = await store.threadRoot(
        thread,
        serverFirst: store.latestReplyOf(thread) == null,
      );
      _failures.remove(thread);
      _waits.remove(thread);
      if (!_rootsRead.isClosed) _rootsRead.add(null);
    } on Object catch (e, s) {
      final failures = (_failures[thread] ?? 0) + 1;
      _failures[thread] = failures;
      _waits[thread] = (1 << (failures - 1)) - 1;
      if (_isFinal(e)) _givenUp.add(thread);
      Logs().w('Unable to read the root of a followed thread', e, s);
    } finally {
      _fetching.remove(thread);
    }
  }
}
