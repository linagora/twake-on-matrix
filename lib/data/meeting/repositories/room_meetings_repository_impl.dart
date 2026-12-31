import 'package:twake_chat/data/meeting/datasources/room_meetings_datasource.dart';
import 'package:twake_chat/domain/meeting/entities/room_meeting.dart';
import 'package:twake_chat/domain/meeting/repositories/room_meetings_repository.dart';

class RoomMeetingsRepositoryImpl implements RoomMeetingsRepository {
  const RoomMeetingsRepositoryImpl(this._datasource);

  final RoomMeetingsDatasource _datasource;

  @override
  Stream<List<RoomMeeting>> watchRoomMeetings(String roomId) =>
      _datasource.watchRoomMeetings(roomId);
}
