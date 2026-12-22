import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:twake_chat/config/go_routes/app_routes.dart';
import 'package:twake_chat/domain/archived_rooms/entities/archive_entry.dart';
import 'package:twake_chat/domain/archived_rooms/entities/archive_snapshot.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/archive/providers/archive_controller.dart';
import 'package:twake_chat/pages/archive/states/archive_state.dart';
import 'package:twake_chat/pages/archive/widgets/archive_actions.dart';
import 'package:twake_chat/pages/archive/widgets/archive_body.dart';
import 'package:twake_chat/pages/archive/widgets/archived_room_row.dart';
import 'package:twake_chat/widgets/twake_components/twake_loading/center_loading_indicator.dart';
import 'package:twake_chat/widgets/twake_components/twake_loading/twake_progress_indicator.dart';

class ArchiveList extends ConsumerWidget {
  const ArchiveList({
    required this.snapshot,
    required this.state,
    required this.actions,
    super.key,
  });

  final ArchiveSnapshot snapshot;
  final ArchiveState state;
  final ArchiveActions actions;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rooms = state.visibleRooms(snapshot.rooms);
    void retry() => ref.read(archiveControllerProvider.notifier).retry();
    if (rooms.isEmpty) {
      return switch (snapshot.serverArchive) {
        ServerArchiveStatus.loading => const CenterLoadingIndicator(
          size: TwakeProgressIndicatorSize.large,
        ),
        ServerArchiveStatus.failed => ArchiveRetry(onRetry: retry),
        ServerArchiveStatus.loaded => Center(
          child: Text(L10n.of(context)!.archiveEmpty),
        ),
      };
    }
    return Column(
      children: [
        _ServerStatus(status: snapshot.serverArchive, onRetry: retry),
        Expanded(
          child: ListView.builder(
            itemCount: rooms.length,
            itemBuilder: (context, index) =>
                _row(context, actions, rooms[index]),
          ),
        ),
      ],
    );
  }

  Widget _row(BuildContext context, ArchiveActions actions, ArchiveEntry room) {
    final rowLocked =
        state.isClearing || state.pendingRoomIds.contains(room.roomId);
    return ArchivedRoomRow(
      key: ValueKey(room.roomId),
      room: room,
      onTap: room.hasHistory
          ? () => ArchiveRoomRoute(roomid: room.roomId).go(context)
          : null,
      onRejoin: rowLocked
          ? null
          : () => actions.rejoin(room, snapshot.accountId),
      onForget: rowLocked
          ? null
          : () => actions.forget(room, snapshot.accountId),
    );
  }
}

class _ServerStatus extends StatelessWidget {
  const _ServerStatus({required this.status, required this.onRetry});

  final ServerArchiveStatus status;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => switch (status) {
    ServerArchiveStatus.loading => const LinearProgressIndicator(minHeight: 2),
    ServerArchiveStatus.failed => ListTile(
      title: Text(L10n.of(context)!.oopsSomethingWentWrong),
      trailing: TextButton(
        onPressed: onRetry,
        child: Text(L10n.of(context)!.retry),
      ),
    ),
    ServerArchiveStatus.loaded => const SizedBox.shrink(),
  };
}
