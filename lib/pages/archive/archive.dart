import 'package:twake_chat/utils/dialog/twake_dialog.dart';
import 'package:flutter/material.dart';

import 'package:adaptive_dialog/adaptive_dialog.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';

import 'package:matrix/matrix.dart';

import 'package:twake_chat/pages/archive/archive_view.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:twake_chat/providers/archived_rooms_keeper_provider.dart';
import 'package:twake_chat/providers/matrix_client_provider.dart';

class Archive extends ConsumerStatefulWidget {
  const Archive({super.key});

  @override
  ArchiveController createState() => ArchiveController();
}

class ArchiveController extends ConsumerState<Archive> {
  List<Room>? archive;

  Future<List<Room>> getArchive(BuildContext context) async {
    final archive = this.archive;
    if (archive != null) return archive;
    final client = ref.read(matrixClientProvider);
    final syncedById = {
      for (final room in client.rooms)
        if (room.membership == Membership.leave) room.id: room,
    };
    final loaded = await client.loadArchive();
    final merged = <Room>[];
    final seen = <String>{};
    for (final room in loaded) {
      merged.add(syncedById[room.id] ?? room);
      seen.add(room.id);
    }
    for (final MapEntry(:key, :value) in syncedById.entries) {
      if (seen.add(key)) merged.add(value);
    }
    return this.archive = merged;
  }

  void forgetAllAction() async {
    final archive = this.archive;
    if (archive == null) return;
    final keeper = ref.read(archivedRoomsKeeperProvider);
    if (await showOkCancelAlertDialog(
          useRootNavigator: false,
          context: context,
          title: L10n.of(context)!.areYouSure,
          okLabel: L10n.of(context)!.yes,
          cancelLabel: L10n.of(context)!.cancel,
          message: L10n.of(context)!.clearArchive,
        ) !=
        OkCancelResult.ok) {
      return;
    }
    await TwakeDialog.showFutureLoadingDialogFullScreen(
      future: () async {
        while (archive.isNotEmpty) {
          Logs().v('Forget room ${archive.last.getLocalizedDisplayname()}');
          await keeper.forgetAndDrop(archive.last);
          archive.removeLast();
        }
      },
    );
    if (!mounted) return;
    setState(() {});
  }

  @override
  Widget build(BuildContext context) => ArchiveView(this);
}
