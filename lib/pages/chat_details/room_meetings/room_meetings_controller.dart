import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/domain/meeting/entities/room_meeting.dart';
import 'package:twake_chat/domain/meeting/usecases/watch_room_meetings_usecase.provider.dart';

part 'room_meetings_controller.g.dart';

@riverpod
class RoomMeetingsController extends _$RoomMeetingsController {
  @override
  Stream<List<RoomMeeting>> build(String roomId) =>
      ref.watch(watchRoomMeetingsUseCaseProvider).execute(roomId);
}
