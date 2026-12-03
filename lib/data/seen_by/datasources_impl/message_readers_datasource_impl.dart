import 'package:matrix/matrix.dart';
import 'package:twake_chat/data/seen_by/datasources/message_readers_datasource.dart';
import 'package:twake_chat/domain/seen_by/entities/message_reader.dart';
import 'package:twake_chat/domain/seen_by/entities/message_receipts.dart';
import 'package:twake_chat/domain/seen_by/entities/read_receipt.dart';
import 'package:twake_chat/domain/seen_by/entities/seen_by_message.dart';
import 'package:twake_chat/domain/seen_by/exceptions/seen_by_exception.dart';

class MessageReadersDatasourceImpl implements MessageReadersDatasource {
  const MessageReadersDatasourceImpl(this._client);

  final Client? _client;

  @override
  Future<MessageReceipts> receiptsOf(
    SeenByMessage message, {
    List<String> loadedEventIdsNewestFirst = const [],
  }) async {
    final (client, room) = _clientAndRoom(message.roomId);
    final receiptsInScope = _receiptsInScope(room, message.threadRootId);
    return MessageReceipts(
      receiptsInScope: receiptsInScope,
      eventIdsNewestFirst: await _eventIdsNewestFirst(
        client,
        room,
        message.eventId,
        loadedEventIdsNewestFirst,
      ),
      excludedUserIds: _excludedUserIds(
        client,
        room,
        message.senderId,
        receiptsInScope,
      ),
    );
  }

  @override
  Future<List<MessageReader>> readersOf(
    String roomId,
    List<ReadReceipt> receipts,
  ) async {
    final (_, room) = _clientAndRoom(roomId);
    return Future.wait([
      for (final receipt in receipts) _toReader(room, receipt),
    ]);
  }

  (Client, Room) _clientAndRoom(String roomId) {
    final client = _client;
    final room = client?.getRoomById(roomId);
    if (client == null || room == null) {
      throw SeenByRoomNotFoundException(roomId);
    }
    return (client, room);
  }

  List<ReadReceipt> _receiptsInScope(Room room, String? threadRootId) {
    final receiptState = room.receiptState;
    final threadTimeline = threadRootId == null
        ? receiptState.mainThread
        : receiptState.byThread[threadRootId];
    return [
      ..._receiptsOf(receiptState.global),
      if (threadTimeline != null) ..._receiptsOf(threadTimeline),
    ];
  }

  Iterable<ReadReceipt> _receiptsOf(LatestReceiptStateForTimeline timeline) =>
      timeline.otherUsers.entries.map(
        (entry) => ReadReceipt(
          userId: entry.key,
          eventId: entry.value.eventId,
          readAt: entry.value.timestamp,
        ),
      );

  Set<String> _excludedUserIds(
    Client client,
    Room room,
    String senderId,
    List<ReadReceipt> receiptsInScope,
  ) => {
    ?client.userID,
    senderId,
    ...client.ignoredUsers,
    for (final receipt in receiptsInScope)
      if (_isNoLongerMember(room, receipt.userId)) receipt.userId,
  };

  bool _isNoLongerMember(Room room, String userId) {
    final membership = room
        .getState(EventTypes.RoomMember, userId)
        ?.content['membership'];
    return membership == 'leave' || membership == 'ban';
  }

  Future<List<String>> _eventIdsNewestFirst(
    Client client,
    Room room,
    String eventId,
    List<String> loadedEventIdsNewestFirst,
  ) async {
    if (loadedEventIdsNewestFirst.contains(eventId)) {
      return loadedEventIdsNewestFirst;
    }
    try {
      return await client.database.getEventIdList(room);
    } on Exception catch (e) {
      Logs().w('MessageReadersDatasourceImpl: event order unavailable', e);
      return const [];
    }
  }

  Future<MessageReader> _toReader(Room room, ReadReceipt receipt) async {
    final user =
        await _requestUser(room, receipt.userId) ??
        room.unsafeGetUserFromMemoryOrFallback(receipt.userId);
    return MessageReader(
      userId: receipt.userId,
      displayName: user.calcDisplayname(),
      avatarUri: user.avatarUrl,
      readAt: receipt.readAt,
    );
  }

  Future<User?> _requestUser(Room room, String userId) async {
    try {
      return await room.requestUser(userId, ignoreErrors: true);
    } on Exception catch (e) {
      Logs().w('MessageReadersDatasourceImpl: member lookup failed', e);
      return null;
    }
  }
}
