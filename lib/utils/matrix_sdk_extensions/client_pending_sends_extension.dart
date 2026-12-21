import 'package:matrix/matrix.dart';
import 'package:twake_chat/domain/matrix_events/poll_event_types.dart';
import 'package:twake_chat/domain/services/room_send_queue_service.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/room_local_echo_extension.dart';

/// Knows the transaction ids generated since the app started.
abstract interface class TransactionIdsOfThisRun {
  bool isOfThisRun(String txid);

  /// Only the resume of pending sends needs them.
  void forgetTransactionIdsOfThisRun();
}

extension ClientPendingSendsExtension on Client {
  /// Marks a send that only makes sense within the run that started it.
  static const String notResentTxidPrefix = 'not-resent-';

  static const Set<String> _resentTypes = {
    EventTypes.Message,
    ...PollEventTypes.responses,
    ...PollEventTypes.ends,
  };

  static const Set<String> _files = {
    MessageTypes.Image,
    MessageTypes.Video,
    MessageTypes.Audio,
    MessageTypes.File,
  };

  /// Sends again the messages a previous run left pending, oldest first and
  /// before any new send of their room. The transaction id stays: the server
  /// keeps one copy of a message it already got. A file whose upload had not
  /// ended cannot resume and fails.
  Future<void> resumePendingSends(RoomSendQueueService sendQueue) async {
    final List<({String roomId, List<Future<String?>> sends})> resumed;
    try {
      await roomsLoading;
      resumed = await Future.wait([
        for (final Room room in rooms)
          sendQueue
              .enqueue(room.id, () => _sendPendingOrLog(room))
              .then((sends) => (roomId: room.id, sends: sends)),
      ]);
    } finally {
      final Object self = this;
      if (self is TransactionIdsOfThisRun) {
        self.forgetTransactionIdsOfThisRun();
      }
    }
    await Future.wait([
      for (final room in resumed) _awaitSends(room.roomId, room.sends),
    ]);
  }

  Future<void> _awaitSends(String roomId, List<Future<String?>> sends) async {
    for (final Future<String?> send in sends) {
      try {
        await send;
      } on Exception catch (error, stackTrace) {
        Logs().e(
          'ClientPendingSendsExtension::resumePendingSends(): send failed in '
          'room $roomId',
          error,
          stackTrace,
        );
      }
    }
  }

  // One room that cannot be sorted must not stop the others.
  Future<List<Future<String?>>> _sendPendingOrLog(Room room) async {
    final List<Future<String?>> sends = [];
    try {
      await _sendPending(room, sends);
    } on Exception catch (error, stackTrace) {
      Logs().e(
        'ClientPendingSendsExtension::resumePendingSends(): sort failed in '
        'room ${room.id}',
        error,
        stackTrace,
      );
    }
    return sends;
  }

  Future<void> _sendPending(Room room, List<Future<String?>> sends) async {
    final List<Event> stored = await database.getEventList(
      room,
      onlySending: true,
    );
    if (stored.isEmpty) return;
    await accountDataLoading;
    final String? partner = room.directChatMatrixID;
    if (partner != null) {
      await room.requestUser(
        partner,
        ignoreErrors: true,
        requestState: false,
        requestProfile: false,
      );
    }
    // The store lists the newest first. Sorted before any send: a resend
    // enters the SDK queue.
    final List<({Event event, _PendingAction action})> sorted = [
      for (final Event event in stored.reversed)
        (event: event, action: _actionFor(event, room)),
    ];
    List<Event> having(_PendingAction action) => [
      for (final entry in sorted)
        if (entry.action == action) entry.event,
    ];
    for (final Event event in having(_PendingAction.resend)) {
      sends.add((await _resend(room, event)).done);
    }
    final List<Event> orphans = having(_PendingAction.fail);
    if (orphans.isNotEmpty) await _markFailed(room, orphans);
    for (final Event event in having(_PendingAction.drop)) {
      await event.cancelSend();
    }
  }

  _PendingAction _actionFor(Event event, Room room) {
    final String txid = _txidOf(event);
    if (!_isWaiting(event, txid, room)) return _PendingAction.skip;
    if (txid.startsWith(notResentTxidPrefix)) return _PendingAction.drop;
    if (_isResendable(event)) {
      return room.isAbandonedDMRoom
          ? _PendingAction.fail
          : _PendingAction.resend;
    }
    // A file of this run is not in the SDK queue while it uploads.
    return _isOfThisRun(txid) ? _PendingAction.skip : _PendingAction.fail;
  }

  Future<({Future<String?> done})> _resend(Room room, Event event) =>
      room.startSend(
        () => room.sendEvent(
          event.content,
          type: event.type,
          txid: _txidOf(event),
        ),
      );

  String _txidOf(Event event) => event.transactionId ?? event.eventId;

  bool _isOfThisRun(String txid) {
    final Object self = this;
    return self is TransactionIdsOfThisRun && self.isOfThisRun(txid);
  }

  bool _isWaiting(Event event, String txid, Room room) =>
      event.status.isSending && !room.sendingQueueEventsByTxId.contains(txid);

  bool _isResendable(Event event) =>
      _resentTypes.contains(event.type) && !_needsUpload(event);

  // A caption edit or an uploaded file (a forward) has nothing to upload.
  bool _needsUpload(Event event) =>
      _files.contains(event.messageType) &&
      event.relationshipType != RelationshipTypes.edit &&
      !event.content.containsKey('url') &&
      !event.content.containsKey('file');

  // A sync may have stored the server's copy meanwhile: that one stays.
  Future<void> _markFailed(Room room, List<Event> events) =>
      database.transaction(() async {
        final List<Event> stillSending = [
          for (final Event event in events)
            if ((await database.getEventById(
                  event.eventId,
                  room,
                ))?.status.isSending ??
                false)
              event,
        ];
        if (stillSending.isEmpty) return;
        await handleSync(_failedUpdate(room, stillSending));
      });

  SyncUpdate _failedUpdate(Room room, List<Event> events) => SyncUpdate(
    nextBatch: '',
    rooms: RoomsUpdate(
      join: {
        room.id: JoinedRoomUpdate(
          timeline: TimelineUpdate(
            events: [
              for (final Event event in events)
                MatrixEvent.fromJson(
                  event.toJson()
                    ..['unsigned'] = {
                      ...?event.unsigned,
                      messageSendingStatusKey: EventStatus.error.intValue,
                    },
                ),
            ],
          ),
        ),
      },
    ),
  );
}

enum _PendingAction { skip, resend, fail, drop }
