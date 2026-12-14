import 'package:twake_chat/domain/meeting/entities/room_meeting.dart';

abstract class RoomMeetingsDatasource {
  Stream<List<RoomMeeting>> watchRoomMeetings(String roomId);
}
