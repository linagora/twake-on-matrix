import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/domain/room_members/exceptions/room_members_exception.dart';
import 'package:twake_chat/domain/room_members/usecases/ban_members_usecase.provider.dart';
import 'package:twake_chat/domain/room_members/usecases/remove_member_usecase.provider.dart';
import 'package:twake_chat/domain/room_members/usecases/set_member_power_level_usecase.provider.dart';
import 'package:twake_chat/domain/room_members/usecases/unban_member_usecase.provider.dart';
import 'package:twake_chat/pages/chat_details/room_members_state.dart';

part 'room_members_controller.g.dart';

/// Runs one member action at a time per room; calls made while busy are ignored.
@riverpod
class RoomMembersController extends _$RoomMembersController {
  @override
  RoomMembersState build(String roomId) => const RoomMembersState.idle();

  Future<void> changeRole({required String userId, required int powerLevel}) =>
      _run(
        RoomMembersAction.changeRole,
        () => ref
            .read(setMemberPowerLevelUseCaseProvider)
            .execute(roomId: roomId, userId: userId, powerLevel: powerLevel),
      );

  Future<void> removeMember(String userId) => _run(
    RoomMembersAction.removeMember,
    () => ref
        .read(removeMemberUseCaseProvider)
        .execute(roomId: roomId, userId: userId),
  );

  Future<void> removeMembers(List<String> userIds) {
    if (userIds.isEmpty) return Future.value();
    return _run(
      RoomMembersAction.remove,
      () => ref
          .read(banMembersUseCaseProvider)
          .execute(roomId: roomId, userIds: userIds),
    );
  }

  Future<void> unban(String userId) => _run(
    RoomMembersAction.unban,
    () => ref
        .read(unbanMemberUseCaseProvider)
        .execute(roomId: roomId, userId: userId),
  );

  Future<void> _run(
    RoomMembersAction action,
    Future<void> Function() execute,
  ) async {
    if (state is RoomMembersBusy) return;
    state = RoomMembersState.busy(action);
    try {
      await execute();
      if (!ref.mounted) return;
      state = RoomMembersState.done(action);
    } on RoomMembersException catch (error) {
      if (!ref.mounted) return;
      state = RoomMembersState.failed(action, error);
    } catch (error) {
      if (ref.mounted) {
        state = RoomMembersState.failed(
          action,
          RoomMembersFailedException(error.toString()),
        );
      }
      rethrow;
    } finally {
      if (ref.mounted && state is RoomMembersBusy) {
        state = const RoomMembersState.idle();
      }
    }
  }
}
