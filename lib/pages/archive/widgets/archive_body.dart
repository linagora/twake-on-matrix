import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:twake_chat/domain/archived_rooms/entities/archive_snapshot.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/archive/providers/archive_controller.dart';
import 'package:twake_chat/pages/archive/states/archive_state.dart';
import 'package:twake_chat/pages/archive/widgets/archive_actions.dart';
import 'package:twake_chat/pages/archive/widgets/archive_list.dart';
import 'package:twake_chat/widgets/twake_components/twake_loading/center_loading_indicator.dart';
import 'package:twake_chat/widgets/twake_components/twake_loading/twake_progress_indicator.dart';

class ArchiveBody extends ConsumerWidget {
  const ArchiveBody({required this.snapshot, required this.state, super.key});

  final AsyncValue<ArchiveSnapshot> snapshot;
  final ArchiveState state;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    void retry() => ref.read(archiveControllerProvider.notifier).retry();
    final actions = ArchiveActions(context, ref);
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child: Text(
            L10n.of(context)!.archiveHelp,
            textAlign: TextAlign.center,
          ),
        ),
        Expanded(
          child: snapshot.when(
            skipLoadingOnRefresh: false,
            loading: () => const CenterLoadingIndicator(
              size: TwakeProgressIndicatorSize.large,
            ),
            error: (_, _) => ArchiveRetry(onRetry: retry),
            data: (data) =>
                ArchiveList(snapshot: data, state: state, actions: actions),
          ),
        ),
      ],
    );
  }
}

class ArchiveRetry extends StatelessWidget {
  const ArchiveRetry({required this.onRetry, super.key});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          L10n.of(context)!.oopsSomethingWentWrong,
          textAlign: TextAlign.center,
        ),
        TextButton(onPressed: onRetry, child: Text(L10n.of(context)!.retry)),
      ],
    ),
  );
}
