import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/domain/room_members/exceptions/room_members_exception.dart';
import 'package:twake_chat/domain/room_members/usecases/transfer_ownership_usecase.provider.dart';
import 'package:twake_chat/pages/profile_info/profile_info_body/transfer_ownership_state.dart';

part 'transfer_ownership_controller.g.dart';

@riverpod
class TransferOwnershipController extends _$TransferOwnershipController {
  @override
  TransferOwnershipState build(String roomId) =>
      const TransferOwnershipState.idle();

  Future<void> transfer(String userId) async {
    if (state is TransferOwnershipBusy) return;
    state = const TransferOwnershipState.busy();
    try {
      await ref
          .read(transferOwnershipUseCaseProvider)
          .execute(roomId: roomId, userId: userId);
      if (!ref.mounted) return;
      state = const TransferOwnershipState.done();
    } on RoomMembersException catch (error) {
      if (!ref.mounted) return;
      state = TransferOwnershipState.failed(error);
    } catch (error) {
      if (ref.mounted) {
        state = TransferOwnershipState.failed(
          RoomMembersFailedException(error.toString()),
        );
      }
      rethrow;
    }
  }
}
