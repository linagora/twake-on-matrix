import 'package:matrix/matrix.dart';
import 'package:twake_chat/config/default_power_level_member.dart';
import 'package:twake_chat/data/delete_group/datasources/delete_group_datasource.dart';
import 'package:twake_chat/domain/delete_group/exceptions/delete_group_exception.dart';

final class DeleteGroupDatasourceImpl implements DeleteGroupDatasource {
  const DeleteGroupDatasourceImpl(this._client, {this.onForgotten});

  final Client? _client;
  final Future<void> Function(Client client, String roomId)? onForgotten;

  @override
  bool canDelete(String roomId) {
    final room = _client?.getRoomById(roomId);
    return room != null && _canDelete(room);
  }

  @override
  Stream<bool> watchCanDelete(String roomId) async* {
    final room = _client?.getRoomById(roomId);
    if (room == null) {
      yield false;
      return;
    }
    var canDelete = _canDelete(room);
    yield canDelete;
    await for (final _ in room.onUpdate.stream) {
      final next = _canDelete(room);
      if (next == canDelete) continue;
      canDelete = next;
      yield next;
    }
  }

  @override
  Future<void> close(String roomId) => _guard(() async {
    final room = _room(roomId);
    if (room.joinRules != JoinRules.invite) {
      await _retryOnceWhenRateLimited(
        () => room.setJoinRules(JoinRules.invite),
      );
    }
    await room.client.setRoomVisibilityOnDirectory(
      roomId,
      visibility: Visibility.private,
    );
  });

  @override
  Future<List<String>> fetchOtherMemberIds(String roomId) async {
    final room = _room(roomId);
    final members = await _guard(
      () => room.requestParticipants(
        [Membership.join, Membership.invite],
        false,
        null,
        true,
      ),
    );
    return [
      for (final member in members)
        if (member.id != room.client.userID) member.id,
    ];
  }

  @override
  Future<void> kick({required String roomId, required String userId}) =>
      _guard(() => _retryOnceWhenRateLimited(() => _room(roomId).kick(userId)));

  @override
  Future<void> leaveAndForget(String roomId) async {
    final room = _room(roomId);
    await _guard(() => _retryOnceWhenRateLimited(room.leave));
    try {
      await room.forget();
      await onForgotten?.call(room.client, roomId);
    } on Exception catch (e, s) {
      Logs().w('DeleteGroupDatasourceImpl: forgetting $roomId failed', e, s);
    }
  }

  static bool _canDelete(Room room) {
    if (!_isGroup(room)) return false;
    if (!room.canKick) return false;
    final ownLevel = room.ownPowerLevel;
    if (ownLevel < PowerLevel(DefaultPowerLevelMember.owner.powerLevel)) {
      return false;
    }
    final levels = room.getState(EventTypes.RoomPowerLevels)?.content;
    // Members missing from `users` get `users_default`.
    if (PowerLevel(levels?.tryGet<int>('users_default') ?? 0) >= ownLevel) {
      return false;
    }
    final ranked = {
      ...?levels?.tryGetMap<String, Object?>('users')?.keys,
      ...room.creatorUserIds,
    }..remove(room.client.userID);
    return ranked.every(
      (userId) =>
          room.getPowerLevelByUserId(userId) < ownLevel ||
          !_mayBeMember(room, userId),
    );
  }

  static final _memberStates = {Membership.join.name, Membership.invite.name};

  static bool _isGroup(Room room) => !room.isDirectChat && !room.isSpace;

  /// A member whose state is not loaded yet counts as one.
  static bool _mayBeMember(Room room, String userId) {
    final membership = room
        .getState(EventTypes.RoomMember, userId)
        ?.content
        .tryGet<String>('membership');
    return membership == null || _memberStates.contains(membership);
  }

  Room _room(String roomId) {
    final client = _client;
    if (client == null) {
      throw const DeleteGroupFailedException('No active Matrix client');
    }
    final room = client.getRoomById(roomId);
    if (room == null) throw DeleteGroupFailedException('Unknown room $roomId');
    return room;
  }

  static const _maxRateLimitWait = Duration(seconds: 30);

  static Future<void> _retryOnceWhenRateLimited(
    Future<void> Function() action,
  ) async {
    try {
      await action();
    } on MatrixException catch (e) {
      final wait = _retryAfter(e);
      if (e.error != MatrixError.M_LIMIT_EXCEEDED ||
          wait == null ||
          wait > _maxRateLimitWait) {
        rethrow;
      }
      await Future.delayed(wait);
      await action();
    }
  }

  static Duration? _retryAfter(MatrixException e) {
    final seconds = int.tryParse(
      e.response?.headers['retry-after']?.trim() ?? '',
    );
    if (seconds != null) return Duration(seconds: seconds);
    final retryAfterMs = e.retryAfterMs;
    return retryAfterMs == null ? null : Duration(milliseconds: retryAfterMs);
  }

  static Future<T> _guard<T>(Future<T> Function() action) async {
    try {
      return await action();
    } on DeleteGroupException {
      rethrow;
    } on MatrixException catch (e, s) {
      if (e.error == MatrixError.M_FORBIDDEN) {
        Logs().w('DeleteGroupDatasourceImpl: forbidden', e, s);
        Error.throwWithStackTrace(
          const DeleteGroupPermissionDeniedException(),
          s,
        );
      }
      Logs().e('DeleteGroupDatasourceImpl: Matrix error', e, s);
      Error.throwWithStackTrace(DeleteGroupFailedException(e.toString()), s);
    } on Exception catch (e, s) {
      Logs().e('DeleteGroupDatasourceImpl: failed', e, s);
      Error.throwWithStackTrace(DeleteGroupFailedException(e.toString()), s);
    }
  }
}
