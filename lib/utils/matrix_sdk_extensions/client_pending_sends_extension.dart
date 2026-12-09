import 'package:matrix/matrix.dart';
import 'package:twake_chat/domain/services/room_send_queue_service.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/room_local_echo_extension.dart';

/// Knows the transaction ids generated since the app started.
abstract interface class TransactionIdsOfThisRun {
  bool isOfThisRun(String txid);
}

extension ClientPendingSendsExtension on Client {
  /// Marks a send that only makes sense within the run that started it.
  static const String notResentTxidPrefix = 'not-resent-';

  static const Set<String> _files = {
    MessageTypes.Image,
    MessageTypes.Video,
    MessageTypes.Audio,
    MessageTypes.File,
  };

  /// Sends again the texts a previous run left pending, oldest first and
  /// before any new send of their room. The transaction id stays: the server
  /// keeps one copy of a text it already got. Other sends of a previous run
  /// cannot resume and fail.
  Future<void> resumePendingSends(RoomSendQueueService sendQueue) async {
    await roomsLoading;
    await Future.wait([
      for (final Room room in rooms) _resumePendingSends(room, sendQueue),
    ]);
  }

  Future<void> _resumePendingSends(
    Room room,
    RoomSendQueueService sendQueue,
  ) async {
    final List<Future<String?>> sends = await sendQueue.enqueue(
      room.id,
      () => _sendPending(room),
    );
    for (final Future<String?> send in sends) {
      try {
        await send;
      } on Exception catch (error, stackTrace) {
        Logs().e(
          'ClientPendingSendsExtension::resumePendingSends(): send failed in '
          'room ${room.id}',
          error,
          stackTrace,
        );
      }
    }
  }

  Future<List<Future<String?>>> _sendPending(Room room) async {
    final List<Event> stored = await database.getEventList(
      room,
      onlySending: true,
    );
    final List<Future<String?>> sends = [];
    final List<Event> orphans = [];
    final List<Event> dropped = [];
    // The store lists the newest first.
    for (final Event event in stored.reversed) {
      final String txid = event.transactionId ?? event.eventId;
      if (!_isWaiting(event, txid, room)) continue;
      if (txid.startsWith(notResentTxidPrefix)) {
        dropped.add(event);
        continue;
      }
      if (!_isResendable(event)) {
        // A file of this run is not in the SDK queue while it uploads.
        if (!_isOfThisRun(txid)) orphans.add(event);
        continue;
      }
      final send = await room.startSend(
        () => room.sendEvent(event.content, type: event.type, txid: txid),
      );
      sends.add(send.done);
    }
    if (orphans.isNotEmpty) await _markFailed(room, orphans);
    for (final Event event in dropped) {
      await event.cancelSend();
    }
    return sends;
  }

  bool _isOfThisRun(String txid) {
    final Object self = this;
    return self is TransactionIdsOfThisRun && self.isOfThisRun(txid);
  }

  bool _isWaiting(Event event, String txid, Room room) =>
      event.status.isSending && !room.sendingQueueEventsByTxId.contains(txid);

  bool _isResendable(Event event) =>
      event.type == EventTypes.Message && !_files.contains(event.messageType);

  Future<void> _markFailed(Room room, List<Event> events) => handleSync(
    SyncUpdate(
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
    ),
  );
}
