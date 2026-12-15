import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/data/meeting/datasources_impl/room_meetings_datasource_impl.provider.dart';
import 'package:twake_chat/data/meeting/repositories/room_meetings_repository_impl.provider.dart';
import 'package:twake_chat/domain/meeting/entities/meeting.dart';
import 'package:twake_chat/domain/meeting/entities/room_meeting.dart';
import 'package:twake_chat/domain/meeting/repositories/room_meetings_repository.dart';
import 'package:twake_chat/domain/meeting/usecases/watch_room_meetings_usecase.provider.dart';

class _FakeRepository implements RoomMeetingsRepository {
  @override
  Stream<List<RoomMeeting>> watchRoomMeetings(String roomId) => Stream.value([
    RoomMeeting(
      id: 'a',
      meeting: Meeting(
        title: 'Roadmap',
        start: DateTime.utc(2099, 1, 5, 9),
        end: DateTime.utc(2099, 1, 5, 10),
        isAllDay: false,
      ),
    ),
  ]);
}

void main() {
  test('leaves out the meetings ended by the clock of its provider', () async {
    final container = ProviderContainer.test(
      retry: (_, _) => null,
      overrides: [
        roomMeetingsRepositoryProvider.overrideWithValue(_FakeRepository()),
        roomMeetingsClockProvider.overrideWithValue(() => DateTime.utc(2100)),
      ],
    );

    final meetings = await container
        .read(watchRoomMeetingsUseCaseProvider)
        .execute('!room:example.org')
        .first;

    expect(meetings, isEmpty);
  });
}
