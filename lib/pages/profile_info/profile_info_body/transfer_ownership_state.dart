import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:twake_chat/domain/room_members/exceptions/room_members_exception.dart';

part 'transfer_ownership_state.freezed.dart';

@freezed
sealed class TransferOwnershipState with _$TransferOwnershipState {
  const factory TransferOwnershipState.idle() = TransferOwnershipIdle;

  const factory TransferOwnershipState.busy() = TransferOwnershipBusy;

  const factory TransferOwnershipState.done() = TransferOwnershipDone;

  const factory TransferOwnershipState.failed(RoomMembersException error) =
      TransferOwnershipFailed;
}
