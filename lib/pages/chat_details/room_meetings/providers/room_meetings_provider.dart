import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/domain/meeting/entities/room_meeting.dart';
import 'package:twake_chat/domain/meeting/usecases/watch_room_meetings_usecase.provider.dart';

part 'room_meetings_provider.g.dart';

@riverpod
Stream<List<RoomMeeting>> roomMeetings(Ref ref, String roomId) =>
    ref.watch(watchRoomMeetingsUseCaseProvider).execute(roomId);
