import 'package:matrix/matrix.dart';
import 'package:twake_chat/domain/services/room_send_queue_service.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/room_local_echo_extension.dart';

extension ClientPendingSendsExtension on Client {
  static const Set<String> _files = {
    MessageTypes.Image,
    MessageTypes.Video,
    MessageTypes.Audio,
    MessageTypes.File,
  };

  /// Sends again the texts a previous run left pending, oldest first and
  /// before any new send of their room. The transaction id stays: the server
  /// keeps one copy of a text it already got.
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
    // The store lists the newest first.
    for (final Event event in stored.reversed) {
      final String txid = event.transactionId ?? event.eventId;
      if (!_isResendable(event, txid, room)) continue;
      final send = await room.startSend(
        () => room.sendEvent(event.content, type: event.type, txid: txid),
      );
      sends.add(send.done);
    }
    return sends;
  }

  bool _isResendable(Event event, String txid, Room room) {
    if (!event.status.isSending) return false;
    if (event.type != EventTypes.Message) return false;
    if (_files.contains(event.messageType)) return false;
    return !room.sendingQueueEventsByTxId.contains(txid);
  }
}
