import 'dart:async';

import 'package:twake_chat/domain/room_members/repositories/room_members_repository.dart';

class FakeRoomMembersRepository implements RoomMembersRepository {
  // Lazy, so it is created in the test's zone and its error reaches the caller.
  late final pending = Completer<void>();

  @override
  Future<void> setPowerLevel({
    required String roomId,
    required String userId,
    required int powerLevel,
  }) => pending.future;

  @override
  Future<void> banMembers({
    required String roomId,
    required List<String> userIds,
  }) => pending.future;

  @override
  Future<void> removeMember({required String roomId, required String userId}) =>
      pending.future;

  @override
  bool canBan({required String roomId, required String userId}) => true;

  @override
  Future<void> unbanMember({required String roomId, required String userId}) =>
      pending.future;

  @override
  Future<void> transferOwnership({
    required String roomId,
    required String userId,
  }) => pending.future;
}
