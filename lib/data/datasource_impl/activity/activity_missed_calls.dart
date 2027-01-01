import 'dart:async';
import 'dart:math' as math;

import 'package:collection/collection.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/data/datasource_impl/call/call_ring_tracker.dart';
import 'package:twake_chat/domain/matrix_events/call_event_types.dart';
import 'package:twake_chat/domain/model/activity/activity_item.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/event_extension.dart';

/// The missed calls of a room, and what they change in its unread mentions.
typedef RoomMissedCalls = ({List<ActivityItem> items, int countCorrection});

/// The calls the user missed, inferred from the rings (MSC4075) as Twake
/// Space Chat does (its D577): no event tells a missed call. A ring of someone
/// else whose mentions name the user or the room, in a room that notifies,
/// over, and neither answered nor declined on any device. Rings that follow
/// each other within their lifetime are one call.
///
/// Holds the call events seen in this session, and those stored for the rooms
/// unread when it starts.
class ActivityMissedCalls {
  ActivityMissedCalls(this._client);

  final Client _client;

  static const _maxEventsPerRoom = 50;
  static const _masterRuleId = '.m.rule.master';

  /// By room, then by event id.
  final Map<String, Map<String, Event>> _events = {};
  final List<StreamSubscription<Event>> _subscriptions = [];
  final StreamController<void> _changes = StreamController.broadcast();
  Timer? _lapse;
  DateTime? _lapsesAt;

  /// What no sync tells: a ring lapsed, or older events were read.
  Stream<void> get changes => _changes.stream;

  void start() {
    if (_changes.isClosed || _subscriptions.isNotEmpty) return;
    _subscriptions.addAll([
      _client.onTimelineEvent.stream.listen(_keep),
      _client.onHistoryEvent.stream.listen((event) {
        if (_keep(event)) _notify();
      }),
    ]);
    unawaited(_readUnreadRooms());
  }

  void dispose() {
    for (final subscription in _subscriptions) {
      unawaited(subscription.cancel());
    }
    _lapse?.cancel();
    unawaited(_changes.close());
  }

  Future<List<RoomMissedCalls>> read() async => [
    for (final roomId in _events.keys.toList())
      if (_client.getRoomById(roomId) case final room?
          when room.membership == Membership.join)
        await _readRoom(room),
  ];

  void _notify() {
    if (!_changes.isClosed) _changes.add(null);
  }

  Future<void> _readUnreadRooms() async {
    final unread = _client.rooms.where((room) => room.notificationCount > 0);
    for (final room in unread.toList()) {
      if (_changes.isClosed) return;
      try {
        final events = await _client.database.getEventList(
          room,
          limit: _maxEventsPerRoom,
        );
        // Every event is kept, not only the first one.
        if (events.map(_keep).toList().contains(true)) _notify();
      } on Object catch (e, s) {
        Logs().w('Unable to read the stored calls of a room', e, s);
      }
    }
  }

  /// Whether [event] changed what is held.
  bool _keep(Event event) {
    final roomId = event.room.id;
    if (event.type == EventTypes.Redaction) {
      final redacted = event.redacts ?? event.content.tryGet<String>('redacts');
      return _events[roomId]?.remove(redacted) != null;
    }
    if (!_isCallEvent(event)) return false;
    final kept = _events.putIfAbsent(roomId, () => {});
    kept[event.eventId] = event;
    if (kept.length > _maxEventsPerRoom) {
      kept.remove(minBy(kept.values, (held) => held.originServerTs)?.eventId);
    }
    return true;
  }

  bool _isCallEvent(Event event) {
    if (event.redacted) return false;
    final isOwn = event.senderId == _client.userID;
    return CallRingTracker.isDecline(event)
        ? isOwn
        : !isOwn &&
              (event.type == CallEventTypes.callLine ||
                  CallRingTracker.endOfRing(event) != null);
  }

  Future<RoomMissedCalls> _readRoom(Room room) async {
    final rings = _ringsAtUser(room);
    if (rings.isEmpty || !await CallRingTracker.isLoaded(room)) {
      return (items: const <ActivityItem>[], countCorrection: 0);
    }
    final unread = _UnreadRings(room, await _eventOrder(room));
    final items = [
      for (final call in _missedIn(room, rings))
        _item(room, call, isUnread: unread.isUnread(call.last)),
    ];
    final unreadItems = items.where((item) => item.unreadCount > 0).length;
    return (
      items: items,
      countCorrection: unreadItems - unread.countedByServer(rings),
    );
  }

  /// The ids of the stored events of [room], newest first.
  Future<List<String>> _eventOrder(Room room) async {
    try {
      return await _client.database.getEventIdList(room);
    } on Object catch (e, s) {
      Logs().w('Unable to read the order of the events of a room', e, s);
      return const [];
    }
  }

  /// The rings of others aimed at the user that notify, oldest first. « Do not
  /// disturb » silences a call, it does not hide that it was missed.
  List<Event> _ringsAtUser(Room room) {
    final rings = (_events[room.id]?.values ?? const <Event>[])
        .where((event) => CallRingTracker.endOfRing(event) != null)
        .where((ring) => _isAimedAtUser(ring.content))
        .where((ring) => !_client.ignoredUsers.contains(ring.senderId))
        .sorted((a, b) => a.originServerTs.compareTo(b.originServerTs));
    final rules = _client.globalPushRules;
    if (rings.isEmpty || rules == null) return rings;
    rules.override?.removeWhere((rule) => rule.ruleId == _masterRuleId);
    final evaluator = PushruleEvaluator.fromRuleset(rules);
    return rings.where((ring) => evaluator.match(ring).notify).toList();
  }

  bool _isAimedAtUser(Map<String, Object?> content) {
    final mentions = content['m.mentions'];
    if (mentions is! Map) return false;
    final userIds = mentions['user_ids'];
    return mentions['room'] == true ||
        (userIds is List && userIds.contains(_client.userID));
  }

  /// Joining a call clears the earlier missed calls of the room, as in Twake
  /// Space Chat (its D577): the state only tells the last time the user
  /// joined or left. Declining one clears that one only.
  Iterable<_RungCall> _missedIn(Room room, List<Event> rings) {
    final members = [...?room.states[CallEventTypes.callMember]?.values];
    final live = members.where(CallRingTracker.isLiveMembership).toList();
    if (live.any(_isOwn)) return const [];
    final joinedAt = _newest(members.where(_isOwn).whereType<MatrixEvent>());
    final calls = _groupByCall(rings, _declinesIn(room));
    return calls.where((call) {
      if (call.declinedAt != null) return false;
      if (!joinedAt.isBefore(call.first.originServerTs)) return false;
      if (live.isEmpty) return _hasLapsed(call) || call.isLeftByCaller(members);
      return room.isDirectChat ? _hasLapsed(call) : call != calls.last;
    });
  }

  /// When the user declined each ring, by the id of the ring.
  Map<String, DateTime> _declinesIn(Room room) => {
    for (final event in _events[room.id]!.values)
      if (CallRingTracker.isDecline(event))
        ?CallRingTracker.ringIdOf(event): event.originServerTs,
  };

  bool _isOwn(StrippedStateEvent event) => event.senderId == _client.userID;

  static DateTime _newest(Iterable<MatrixEvent> events) => events.fold(
    DateTime.fromMillisecondsSinceEpoch(0),
    (newest, event) =>
        event.originServerTs.isAfter(newest) ? event.originServerTs : newest,
  );

  /// A decline between two rings tells two calls.
  static List<_RungCall> _groupByCall(
    List<Event> rings,
    Map<String, DateTime> declines,
  ) {
    final calls = <_RungCall>[];
    for (final ring in rings) {
      final call = calls.lastOrNull;
      final at = ring.originServerTs;
      final isSameCall =
          call != null &&
          !at.isAfter(call.endsAt) &&
          !(call.declinedAt?.isBefore(at) ?? false);
      if (!isSameCall) calls.add(_RungCall(declines));
      calls.last.rings.add(ring);
    }
    return calls;
  }

  /// A call still ringing is read again once its ring ends.
  bool _hasLapsed(_RungCall call) {
    final now = DateTime.now();
    if (!now.isBefore(call.endsAt)) return true;
    if (!_changes.isClosed && (_lapsesAt?.isAfter(call.endsAt) ?? true)) {
      _lapse?.cancel();
      _lapsesAt = call.endsAt;
      _lapse = Timer(call.endsAt.difference(now), () {
        _lapsesAt = null;
        _notify();
      });
    }
    return false;
  }

  /// Opens at the line its caller left, if any: the chat shows no ring.
  ActivityItem _item(Room room, _RungCall call, {required bool isUnread}) {
    final ring = call.last;
    final caller = room.unsafeGetUserFromMemoryOrFallback(ring.senderId);
    final line = _events[room.id]!.values.firstWhereOrNull(call.isToldBy);
    return ActivityItem(
      kind: ActivityKind.missedCall,
      roomId: room.id,
      roomName: room.getLocalizedDisplayname(),
      time: ring.originServerTs,
      authorName: caller.calcDisplayname(),
      authorAvatarUrl: caller.avatarUrl,
      unreadCount: isUnread ? 1 : 0,
      eventId: line?.eventId,
      isVideoCall:
          line?.callLine?.isVideo ?? ring.content['m.call.intent'] == 'video',
    );
  }
}

/// The rings of one call, oldest first.
class _RungCall {
  _RungCall(this._declines);

  final Map<String, DateTime> _declines;
  final List<Event> rings = [];

  /// When the user declined one of its rings, if they did.
  DateTime? get declinedAt =>
      rings.map((ring) => _declines[ring.eventId]).nonNulls.firstOrNull;

  Event get first => rings.first;

  Event get last => rings.last;

  DateTime get endsAt => CallRingTracker.endOfRing(last)!;

  /// With no one left in the call, a membership the caller wrote after the
  /// ring is a leave.
  bool isLeftByCaller(List<StrippedStateEvent> members) =>
      members.whereType<MatrixEvent>().any(
        (member) =>
            member.senderId == last.senderId &&
            !member.originServerTs.isBefore(last.originServerTs),
      );

  /// Whether [event] is the line the caller wrote for this call.
  bool isToldBy(Event event) =>
      event.callLine != null &&
      rings.any(
        (ring) =>
            ring.senderId == event.senderId &&
            ring.eventId == CallRingTracker.ringIdOf(event),
      );
}

/// Which rings of [room] are unread, and which of them the server already
/// counts among the unread mentions of the room.
class _UnreadRings {
  _UnreadRings(this.room, this._eventOrder);

  final Room room;

  /// Newest first.
  final List<String> _eventOrder;

  /// By position, as Twake Space Chat does: a ring synced after the event the
  /// user read is unread, whatever the dates. By date when one is not stored.
  bool _isRead(Event ring) =>
      [
        room.receiptState.global.latestOwnReceipt,
        room.receiptState.mainThread?.latestOwnReceipt,
      ].nonNulls.any((receipt) {
        final ringAt = _eventOrder.indexOf(ring.eventId);
        final readAt = _eventOrder.indexOf(receipt.eventId);
        return ringAt < 0 || readAt < 0
            ? !ring.originServerTs.isAfter(receipt.timestamp)
            : readAt <= ringAt;
      });

  /// A mention the server reads, so not in an encrypted ring.
  bool _isHighlighted(Event ring) =>
      ring.originalSource?.type != EventTypes.Encrypted &&
      room.client.pushruleEvaluator.match(ring).highlight;

  bool isUnread(Event ring) =>
      !_isRead(ring) && (room.highlightCount > 0 || !_isHighlighted(ring));

  int countedByServer(List<Event> rings) => math.min(
    room.highlightCount,
    rings.where(isUnread).where(_isHighlighted).length,
  );
}
