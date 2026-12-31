import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/data/meeting/datasources/room_meetings_datasource.dart';
import 'package:twake_chat/data/meeting/repositories/room_meetings_repository_impl.dart';
import 'package:twake_chat/domain/meeting/entities/room_meeting.dart';

class _FakeDatasource implements RoomMeetingsDatasource {
  final watchedRooms = <String>[];

  @override
  Stream<List<RoomMeeting>> watchRoomMeetings(String roomId) {
    watchedRooms.add(roomId);
    return Stream.value([RoomMeeting(id: roomId)]);
  }
}

void main() {
  test('exposes the datasource meetings of the asked room', () async {
    final datasource = _FakeDatasource();
    final repository = RoomMeetingsRepositoryImpl(datasource);

    expect(await repository.watchRoomMeetings('!a:s').toList(), [
      const [RoomMeeting(id: '!a:s')],
    ]);
    expect(datasource.watchedRooms, ['!a:s']);
  });
}
