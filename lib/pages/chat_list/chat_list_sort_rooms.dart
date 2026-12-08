import 'package:twake_chat/utils/thread_unread/thread_unread_store.dart';
import 'dart:async';

import 'package:collection/collection.dart';
import 'package:twake_chat/data/deleted_chats/sources/deleted_chats_account_data.dart';
import 'package:twake_chat/domain/model/room/room_extension.dart';
import 'package:twake_chat/domain/model/room/room_preview_result.dart';
import 'package:twake_chat/widgets/matrix.dart';
import 'package:flutter/material.dart';
import 'package:matrix/matrix.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:twake_chat/providers/active_matrix_client_provider.dart';

class ChatListSortRooms extends ConsumerStatefulWidget {
  const ChatListSortRooms({
    super.key,
    required this.rooms,
    required this.builder,
    required this.sortingRoomsNotifier,
  });

  final List<Room> rooms;
  final Widget Function(
    List<Room> sortedRooms,
    Map<String, RoomPreviewResult?> previewByRoomId,
  )
  builder;
  final ValueNotifier<bool> sortingRoomsNotifier;

  @override
  ConsumerState<ChatListSortRooms> createState() => _ChatListSortRoomsState();
}

class _ChatListSortRoomsState extends ConsumerState<ChatListSortRooms> {
  Map<String, RoomPreviewResult?> _previewByRoomId = {};
  List<Room> _sortCache = [];
  Map<String, StreamSubscription?> _roomSubscriptions = {};
  Future<List<Room>>? _sortFuture;

  /// Rooms whose preview is stale and must be recomputed on the next sort.
  /// We keep the last known value in [_previewByRoomId] until the new result
  /// is ready, so the UI never flickers to an empty preview mid-scan.
  final Set<String> _pendingRefresh = {};

  /// Monotonically increasing counter to invalidate stale sort futures.
  /// Each call to [_triggerSort] increments this value. When a sort future
  /// completes, it checks whether its generation matches [_sortGeneration].
  /// If not, the result is discarded (a newer sort has been triggered).
  int _sortGeneration = 0;

  DateTime? _previewTs(String roomId) {
    final result = _previewByRoomId[roomId];
    return result is RoomPreviewFound ? result.event.originServerTs : null;
  }

  DateTime _effectiveSortTs(String roomId, DateTime realLatestEventTime) =>
      _previewTs(roomId) ?? realLatestEventTime;

  RoomSorter sortRoomsBy(Client client) => (a, b) {
    if (client.pinInvitedRooms &&
        a.membership != b.membership &&
        [a.membership, b.membership].any((m) => m == Membership.invite)) {
      return a.membership == Membership.invite ? -1 : 1;
    }
    if (a.isFavourite != b.isFavourite) {
      return a.isFavourite ? -1 : 1;
    }
    if (client.pinUnreadRooms && a.unreadBadgeCount != b.unreadBadgeCount) {
      return b.unreadBadgeCount.compareTo(a.unreadBadgeCount);
    }
    return _effectiveSortTs(
      b.id,
      b.realLatestEventTime,
    ).millisecondsSinceEpoch.compareTo(
      _effectiveSortTs(a.id, a.realLatestEventTime).millisecondsSinceEpoch,
    );
  };

  Future<List<Room>> _sortRooms(int generation) async {
    await Matrix.of(context).initSettingsCompleter.future;
    for (final room in widget.rooms) {
      // Bail out early if the widget was disposed or a newer sort was
      // triggered while we were awaiting.
      if (!mounted || generation != _sortGeneration) return _sortCache;

      if (_previewByRoomId[room.id] != null &&
          !_pendingRefresh.contains(room.id)) {
        continue;
      }

      _pendingRefresh.remove(room.id);
      final preview = await room.lastEventAvailableInPreview();
      final result = await preview.withoutDeleted();

      if (!mounted || generation != _sortGeneration) return _sortCache;

      _previewByRoomId[room.id] = result;
    }

    final client = mounted ? ref.read(activeMatrixClientProvider) : null;
    if (client == null) return _sortCache;

    widget.sortingRoomsNotifier.value = false;
    return List.from(widget.rooms)..sort(sortRoomsBy(client));
  }

  void _triggerSort() {
    _sortGeneration++;
    _sortFuture = _sortRooms(_sortGeneration);
  }

  @override
  void initState() {
    super.initState();
    _previewByRoomId = Map.fromEntries(
      widget.rooms.map((room) => MapEntry(room.id, null)),
    );
    _roomSubscriptions = Map.fromEntries(
      widget.rooms.map(
        (room) => MapEntry(
          room.id,
          room.onUpdate.stream.listen((roomId) {
            _pendingRefresh.add(roomId);
          }),
        ),
      ),
    );
    _triggerSort();
  }

  @override
  void didUpdateWidget(covariant ChatListSortRooms oldWidget) {
    super.didUpdateWidget(oldWidget);
    _previewByRoomId = Map.fromEntries(
      widget.rooms.map(
        (room) => MapEntry(
          room.id,
          _previewByRoomId.putIfAbsent(room.id, () => null),
        ),
      ),
    );
    final removedRooms = oldWidget.rooms
        .whereNot(widget.rooms.contains)
        .toList();
    for (final room in removedRooms) {
      _roomSubscriptions[room.id]?.cancel();
      _pendingRefresh.remove(room.id);
    }
    _roomSubscriptions = Map.fromEntries(
      widget.rooms.map(
        (room) => MapEntry(
          room.id,
          _roomSubscriptions.putIfAbsent(
            room.id,
            () => room.onUpdate.stream.listen((roomId) {
              _pendingRefresh.add(roomId);
            }),
          ),
        ),
      ),
    );
    _triggerSort();
  }

  @override
  void dispose() {
    for (final subscription in _roomSubscriptions.values) {
      subscription?.cancel();
    }
    _roomSubscriptions.clear();
    _pendingRefresh.clear();
    // Invalidate any in-flight sort future so its callbacks become no-ops.
    _sortGeneration++;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder(
      future: _sortFuture,
      builder: (context, snapshot) {
        if (snapshot.data != null) {
          _sortCache = snapshot.data!;
        }

        final sortedRooms = _sortCache.isEmpty ? widget.rooms : _sortCache;
        // The last sort may still hold a room a sync took out of the list:
        // it has no preview any more and would show as a blank tile.
        final roomIds = {for (final room in widget.rooms) room.id};
        // A logout clears the client before the list moves to the next account.
        return widget.builder(
          sortedRooms
              .where(
                (room) => roomIds.contains(room.id) && room.client.isLogged(),
              )
              .toList(),
          _previewByRoomId,
        );
      },
    );
  }
}
