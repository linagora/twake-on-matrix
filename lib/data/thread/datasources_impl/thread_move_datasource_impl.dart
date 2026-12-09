import 'package:matrix/matrix.dart';
import 'package:twake_chat/data/thread/datasources/thread_move_datasource.dart';
import 'package:twake_chat/domain/thread/entities/movable_message.dart';
import 'package:twake_chat/domain/thread/exceptions/thread_exception.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/client_pending_sends_extension.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/thread/thread_summary.dart';
import 'package:twake_chat/utils/offline_failure.dart';
import 'package:twake_chat/utils/string_extension.dart';

class ThreadMoveDatasourceImpl implements ThreadMoveDatasource {
  const ThreadMoveDatasourceImpl(this._client);

  final Client? _client;

  static const String redactionReason = 'Moved to a thread';

  @override
  Future<String?> findThreadRootFor(MovableMessage message) async {
    final quotedEventId = message.quotedEventId;
    final room = _client?.getRoomById(message.roomId);
    if (room == null || quotedEventId == null) return null;
    final quoted = await _eventOrNull(room, quotedEventId);
    if (quoted == null || quoted.redacted) return null;
    return switch (quoted.relationshipType) {
      null => quoted.eventId,
      RelationshipTypes.thread => quoted.relationshipEventId,
      _ => null,
    };
  }

  @override
  Future<void> sendCopyToThread(
    MovableMessage message, {
    required String threadRootId,
    required Map<String, Object?> content,
  }) async {
    try {
      final room = _roomOf(message);
      // Offline, the copy would wait for the server while the original stays.
      if (_isOffline(room.client)) throw ThreadMessageNotSentException(room.id);
      final root = await _eventOrNull(room, threadRootId);
      final lastReplyId = root == null
          ? null
          : ThreadSummary.fromRoot(root)?.lastReply?.eventId;
      // Resent after a restart, the copy would leave the original in place.
      final txid =
          '${ClientPendingSendsExtension.notResentTxidPrefix}'
          '${room.client.generateUniqueTransactionId()}';
      final sentId = await _nullWhenRefused(
        () => room.sendEvent(
          _copyOf(content),
          txid: txid,
          threadRootEventId: threadRootId,
          threadLastEventId: lastReplyId ?? threadRootId,
        ),
      );
      if (sentId != null) return;
      await _removeFailedCopy(room, txid);
      throw ThreadMessageNotSentException(room.id);
    } on ThreadMessageNotSentException {
      rethrow;
    } on Exception catch (e, s) {
      Logs().e('ThreadMoveDatasourceImpl::sendCopyToThread() failed', e, s);
      rethrow;
    }
  }

  @override
  Future<void> redact(MovableMessage message) async {
    try {
      await _roomOf(
        message,
      ).redactEvent(message.eventId, reason: redactionReason);
    } on Exception catch (e, s) {
      Logs().e('ThreadMoveDatasourceImpl::redact() failed', e, s);
      rethrow;
    }
  }

  bool _isOffline(Client client) {
    final sync = client.onSyncStatus.value;
    final error = sync?.error?.exception;
    return sync?.status == SyncStatus.error &&
        error != null &&
        isOfflineFailure(error);
  }

  Room _roomOf(MovableMessage message) {
    final room = _client?.getRoomById(message.roomId);
    if (room == null) throw ThreadRoomNotFoundException(message.roomId);
    return room;
  }

  Future<Event?> _eventOrNull(Room room, String eventId) async {
    try {
      return await room.getEventById(eventId);
    } on Exception catch (e, s) {
      Logs().w('ThreadMoveDatasourceImpl: unable to load an event', e, s);
      return null;
    }
  }

  Future<String?> _nullWhenRefused(Future<String?> Function() send) async {
    try {
      return await send();
    } on Exception catch (e, s) {
      Logs().w('ThreadMoveDatasourceImpl: the copy was refused', e, s);
      return null;
    }
  }

  Future<void> _removeFailedCopy(Room room, String txid) async {
    try {
      final failed = await room.client.database.getEventById(txid, room);
      if (failed == null || failed.status.isSent) return;
      await failed.cancelSend();
    } on Exception catch (e, s) {
      Logs().w('ThreadMoveDatasourceImpl: unable to remove the copy', e, s);
    }
  }

  Map<String, Object?> _copyOf(Map<String, Object?> content) {
    final copy = Map<String, Object?>.of(content)
      ..remove('m.relates_to')
      ..remove('m.new_content')
      ..['m.mentions'] = <String, Object?>{};
    final body = copy['body'];
    if (body is String) copy['body'] = _withoutBodyFallback(body);
    final html = copy['formatted_body'];
    if (html is String) copy['formatted_body'] = html.removeReplyFallback();
    return copy;
  }

  String _withoutBodyFallback(String body) {
    if (!body.startsWith('> <@') && !body.startsWith('> * <@')) return body;
    final lines = body.split('\n');
    final separator = lines.indexWhere((line) => !line.startsWith('>'));
    if (separator == -1 || lines[separator].isNotEmpty) return body;
    return lines.sublist(separator + 1).join('\n');
  }
}
