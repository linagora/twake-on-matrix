import 'dart:async';

import 'package:twake_chat/domain/archived_rooms/exceptions/archived_rooms_exception.dart';
import 'package:twake_chat/domain/archived_rooms/sources/archived_room_joiner.dart';

class RejoinArchivedRoomUseCase {
  const RejoinArchivedRoomUseCase(this._source);

  final ArchivedRoomJoiner _source;

  Future<void> execute(String roomId) async {
    await _source.join(roomId);
    unawaited(_removeRecordIfPossible(roomId));
    await _source.waitForJoin(roomId);
  }

  Future<void> _removeRecordIfPossible(String roomId) async {
    try {
      await _source.removeRecord(roomId);
    } on ArchivedRoomsException {
      return;
    }
  }
}
