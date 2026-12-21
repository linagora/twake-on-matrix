import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/archive/providers/archive_controller.dart';
import 'package:twake_chat/pages/archive/providers/archive_snapshot_provider.dart';
import 'package:twake_chat/pages/archive/widgets/archive_actions.dart';
import 'package:twake_chat/pages/archive/widgets/archive_body.dart';
import 'package:twake_chat/widgets/twake_components/twake_icon_button.dart';

class Archive extends ConsumerWidget {
  const Archive({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = L10n.of(context)!;
    final snapshot = ref.watch(archiveSnapshotProvider);
    final state = ref.watch(archiveControllerProvider);
    final rooms = state.visibleRooms(snapshot.value?.rooms ?? const []);
    return Scaffold(
      appBar: AppBar(
        leading: TwakeIconButton(
          icon: Icons.chevron_left_outlined,
          tooltip: l10n.back,
          onTap: () => context.pop(),
        ),
        title: Text(l10n.archive),
        actions: [
          if (rooms.isNotEmpty)
            Padding(
              padding: const EdgeInsets.all(8.0),
              child: TextButton.icon(
                onPressed: state.isBusy
                    ? null
                    : () => ArchiveActions(
                        context,
                        ref,
                      ).clear(snapshot.value?.accountId),
                label: Text(l10n.clearArchive),
                icon: const Icon(Icons.cleaning_services_outlined),
              ),
            ),
        ],
      ),
      body: ArchiveBody(snapshot: snapshot, state: state),
    );
  }
}
