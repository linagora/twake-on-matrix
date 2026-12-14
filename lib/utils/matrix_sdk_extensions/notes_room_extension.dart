import 'package:matrix/matrix.dart';

extension NotesRoomExtension on Room {
  static const type = 'app.twake.chat.notes';

  bool get isNotesRoom =>
      getState(EventTypes.RoomCreate)?.content['type'] == type;

  bool isSavedMessagesRoom(String? savedMessagesRoomId) =>
      id == savedMessagesRoomId && isNotesRoom;
}

extension NotesRoomClientExtension on Client {
  static const accountDataType = 'app.twake.chat.notes_room';

  /// The Saved messages room id this device synced, null when none is stored.
  String? get savedMessagesRoomId {
    final roomId = accountData[accountDataType]?.content['room_id'];
    return roomId is String && roomId.startsWith('!') ? roomId : null;
  }
}
