import 'package:twake_chat/domain/archived_rooms/sources/archived_room_forgetter.dart';

class ForgetArchivedRoomUseCase {
  const ForgetArchivedRoomUseCase(this._source);

  final ArchivedRoomForgetter _source;

  Future<void> execute(String roomId) async {
    await _source.forget(roomId);
    await _source.dropForgotten(roomId);
  }
}
