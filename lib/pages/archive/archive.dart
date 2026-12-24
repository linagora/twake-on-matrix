import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/archive/providers/archive_controller.dart';
import 'package:twake_chat/pages/archive/providers/archive_snapshot_provider.dart';
import 'package:twake_chat/pages/archive/widgets/archive_actions.dart';
import 'package:twake_chat/pages/archive/widgets/archive_body.dart';
import 'package:twake_chat/widgets/app_bars/twake_app_bar.dart';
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
      appBar: TwakeAppBar(
        title: l10n.archive,
        context: context,
        withDivider: true,
        enableLeftTitle: true,
        leading: TwakeIconButton(
          paddingAll: 8,
          icon: Icons.arrow_back_ios,
          tooltip: l10n.back,
          onTap: () => context.pop(),
        ),
        actions: [
          if (rooms.isNotEmpty)
            Padding(
              padding: const EdgeInsets.all(8.0),
              child: TextButton(
                onPressed: state.isBusy || snapshot.isLoading
                    ? null
                    : () => ArchiveActions(
                        context,
                        ref,
                      ).clear(snapshot.value?.accountId),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 144),
                  child: Text(
                    l10n.clearArchive,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
            ),
        ],
      ),
      body: ArchiveBody(snapshot: snapshot, state: state),
    );
  }
}
