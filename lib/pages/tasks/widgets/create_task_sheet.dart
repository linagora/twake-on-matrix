import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:twake_chat/domain/tasks/entities/created_task.dart';
import 'package:twake_chat/domain/tasks/entities/task_draft.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/tasks/create_task_controller.dart';
import 'package:twake_chat/pages/tasks/create_task_state.dart';
import 'package:twake_chat/pages/tasks/providers/task_destinations_provider.dart';
import 'package:twake_chat/pages/tasks/widgets/create_task_form.dart';
import 'package:twake_chat/pages/tasks/widgets/create_task_notice.dart';
import 'package:twake_chat/widgets/app_bars/twake_app_bar.dart';
import 'package:twake_chat/widgets/twake_components/twake_icon_button.dart';
import 'package:twake_chat/widgets/twake_components/twake_loading/center_loading_indicator.dart';

class CreateTaskSheet extends ConsumerWidget {
  const CreateTaskSheet({
    super.key,
    required this.draft,
    required this.onCreated,
  });

  static const _padding = EdgeInsets.fromLTRB(16, 8, 16, 16);

  final TaskDraft draft;
  final ValueChanged<CreatedTask> onCreated;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = L10n.of(context)!;
    final isConnecting =
        ref.watch(createTaskControllerProvider) is CreateTaskConnecting;
    final destinations = ref.watch(taskDestinationsProvider);
    final isLoaded = destinations.value?.isNotEmpty ?? false;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TwakeAppBar(
            title: l10n.createTask,
            context: context,
            centerTitle: true,
            isDialog: true,
            leading: TwakeIconButton(
              icon: Icons.close_outlined,
              onTap: Navigator.of(context).pop,
              tooltip: l10n.close,
            ),
          ),
          Flexible(
            child: SingleChildScrollView(
              padding: _padding,
              child: !isLoaded && (isConnecting || destinations.isLoading)
                  ? const Padding(
                      padding: _padding,
                      child: CenterLoadingIndicator(),
                    )
                  : destinations.when(
                      data: (destinations) => destinations.isEmpty
                          ? const CreateTaskNotice(
                              problem: CreateTaskProblem.noBoard,
                            )
                          : CreateTaskForm(
                              draft: draft,
                              destinations: destinations,
                              onCreated: onCreated,
                            ),
                      error: (error, _) => CreateTaskNotice.of(error),
                      loading: () => const CenterLoadingIndicator(),
                    ),
            ),
          ),
        ],
      ),
    );
  }
}
