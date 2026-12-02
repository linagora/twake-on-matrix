import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:twake_chat/domain/room_members/exceptions/room_members_exception.dart';

part 'room_members_state.freezed.dart';

enum RoomMembersAction { changeRole, removeMember, remove, unban }

@freezed
sealed class RoomMembersState with _$RoomMembersState {
  const factory RoomMembersState.idle() = RoomMembersIdle;

  const factory RoomMembersState.busy(RoomMembersAction action) =
      RoomMembersBusy;

  const factory RoomMembersState.done(RoomMembersAction action) =
      RoomMembersDone;

  const factory RoomMembersState.failed(
    RoomMembersAction action,
    RoomMembersException error,
  ) = RoomMembersFailed;
}
