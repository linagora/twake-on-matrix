import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/domain/archived_rooms/entities/archive_snapshot.dart';
import 'package:twake_chat/domain/archived_rooms/exceptions/archived_rooms_exception.dart';
import 'package:twake_chat/domain/archived_rooms/usecases/forget_archived_room_usecase.provider.dart';
import 'package:twake_chat/domain/archived_rooms/usecases/rejoin_archived_room_usecase.provider.dart';
import 'package:twake_chat/pages/archive/providers/archive_snapshot_provider.dart';
import 'package:twake_chat/pages/archive/states/archive_state.dart';

part 'archive_controller.g.dart';

@riverpod
class ArchiveController extends _$ArchiveController {
  @override
  ArchiveState build() {
    ref.listen(archiveSnapshotProvider, _onSnapshot);
    return const ArchiveState();
  }

  void _onSnapshot(
    AsyncValue<ArchiveSnapshot>? previous,
    AsyncValue<ArchiveSnapshot> next,
  ) {
    final snapshot = next.value;
    if (snapshot == null) return;
    if (snapshot.accountId != previous?.value?.accountId) {
      _move((_) => const ArchiveState());
      return;
    }
    final present = {for (final room in snapshot.rooms) room.roomId};
    _move(
      (current) => current.copyWith(
        removedRoomIds: current.removedRoomIds.intersection(present),
      ),
    );
  }

  void retry() {
    if (state.isBusy) return;
    ref.invalidate(archiveSnapshotProvider);
  }

  Future<ArchiveActionResult> rejoin(
    String roomId, {
    required String? accountId,
  }) => _act(
    roomId,
    accountId,
    ref.read(rejoinArchivedRoomUseCaseProvider).execute,
  );

  Future<ArchiveActionResult> forget(
    String roomId, {
    required String? accountId,
  }) => _act(
    roomId,
    accountId,
    ref.read(forgetArchivedRoomUseCaseProvider).execute,
  );

  Future<ArchiveActionResult> clear({required String? accountId}) async {
    if (!_accepts(accountId) || state.pendingRoomIds.isNotEmpty) {
      return ArchiveActionResult.ignored;
    }
    final forget = ref.read(forgetArchivedRoomUseCaseProvider);
    final rooms = state.visibleRooms(
      ref.read(archiveSnapshotProvider).value?.rooms ?? const [],
    );
    _move((current) => current.copyWith(isClearing: true));
    try {
      for (final room in rooms) {
        await forget.execute(room.roomId);
        if (!_isCurrent(accountId)) return ArchiveActionResult.ignored;
        _hide(room.roomId);
      }
      return ArchiveActionResult.done;
    } on ArchivedRoomsException {
      return _outcome(accountId, ArchiveActionResult.failed);
    } finally {
      if (!_switchedAwayFrom(accountId)) {
        _move((current) => current.copyWith(isClearing: false));
      }
    }
  }

  Future<ArchiveActionResult> _act(
    String roomId,
    String? accountId,
    Future<void> Function(String roomId) action,
  ) async {
    if (!_accepts(accountId) || state.pendingRoomIds.contains(roomId)) {
      return ArchiveActionResult.ignored;
    }
    _setPending(roomId, pending: true);
    try {
      await action(roomId);
      return _hideAndReport(roomId, accountId, ArchiveActionResult.done);
    } on ArchivedRoomNotSyncedException {
      return _hideAndReport(
        roomId,
        accountId,
        ArchiveActionResult.rejoinedNotSynced,
      );
    } on ArchivedRoomInvitationRequiredException {
      return _outcome(accountId, ArchiveActionResult.invitationRequired);
    } on ArchivedRoomsException {
      return _outcome(accountId, ArchiveActionResult.failed);
    } finally {
      if (!_switchedAwayFrom(accountId)) _setPending(roomId, pending: false);
    }
  }

  bool _accepts(String? accountId) =>
      !state.isClearing && _isCurrent(accountId);

  bool _isCurrent(String? accountId) {
    if (!ref.mounted) return false;
    final snapshot = ref.read(archiveSnapshotProvider);
    return !snapshot.isLoading && snapshot.value?.accountId == accountId;
  }

  ArchiveActionResult _outcome(String? accountId, ArchiveActionResult result) =>
      _isCurrent(accountId) ? result : ArchiveActionResult.ignored;

  ArchiveActionResult _hideAndReport(
    String roomId,
    String? accountId,
    ArchiveActionResult result,
  ) {
    if (!_isCurrent(accountId)) return ArchiveActionResult.ignored;
    _hide(roomId);
    return result;
  }

  bool _switchedAwayFrom(String? accountId) {
    if (!ref.mounted) return true;
    final current = ref.read(archiveSnapshotProvider).value;
    return current != null && current.accountId != accountId;
  }

  void _hide(String roomId) {
    final rooms = ref.read(archiveSnapshotProvider).value?.rooms ?? const [];
    if (!rooms.any((room) => room.roomId == roomId)) return;
    _move(
      (current) =>
          current.copyWith(removedRoomIds: {...current.removedRoomIds, roomId}),
    );
  }

  void _setPending(String roomId, {required bool pending}) => _move((current) {
    final ids = {...current.pendingRoomIds};
    pending ? ids.add(roomId) : ids.remove(roomId);
    return current.copyWith(pendingRoomIds: ids);
  });

  void _move(ArchiveState Function(ArchiveState current) change) {
    if (ref.mounted) state = change(state);
  }
}
