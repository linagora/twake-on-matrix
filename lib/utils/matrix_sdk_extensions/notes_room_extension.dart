import 'package:matrix/matrix.dart';

extension NotesRoomExtension on Room {
  static const type = 'app.twake.chat.notes';

  bool get isNotesRoom =>
      getState(EventTypes.RoomCreate)?.content['type'] == type;
}
