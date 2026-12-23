import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:twake_chat/domain/meeting/entities/meeting.dart';

part 'room_meeting.freezed.dart';

@freezed
abstract class RoomMeeting with _$RoomMeeting {
  const factory RoomMeeting({required String id, Meeting? meeting}) =
      _RoomMeeting;
}
