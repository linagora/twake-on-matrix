import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:twake_chat/domain/tasks/exceptions/tasks_exception.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/tasks/create_task_controller.dart';
import 'package:twake_chat/pages/tasks/create_task_failure_message.dart';
import 'package:twake_chat/pages/tasks/create_task_state.dart';
import 'package:twake_chat/pages/tasks/providers/task_destinations_provider.dart';
import 'package:twake_chat/pages/tasks/widgets/create_task_error.dart';

enum CreateTaskProblem { signedOut, unreachable, noBoard }

class CreateTaskNotice extends ConsumerWidget {
  const CreateTaskNotice({
    super.key,
    required this.formId,
    required this.problem,
  });

  const CreateTaskNotice.of(Object error, {super.key, required this.formId})
    : problem = error is TasksSignedOut
          ? CreateTaskProblem.signedOut
          : CreateTaskProblem.unreachable;

  static const actionKey = ValueKey('create_task_notice_action');

  final Object formId;
  final CreateTaskProblem problem;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = L10n.of(context)!;
    final isSignedOut = problem == CreateTaskProblem.signedOut;
    final state = ref.watch(createTaskControllerProvider(formId));
    final signInFailure = isSignedOut && state is CreateTaskEditing
        ? state.signInFailure
        : null;
    final signInMessage = signInFailure == null
        ? null
        : const CreateTaskFailureMessage().ofSignIn(l10n, signInFailure);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      spacing: 16,
      children: [
        Text(
          switch (problem) {
            CreateTaskProblem.signedOut => l10n.connectTasksExplanation,
            CreateTaskProblem.unreachable => l10n.tasksUnreachable,
            CreateTaskProblem.noBoard => l10n.noTaskBoard,
          },
          textAlign: TextAlign.center,
          style: LinagoraTextStyle.material().bodyMedium4.copyWith(
            color: Theme.of(context).colorScheme.onSurface,
          ),
        ),
        if (signInMessage != null)
          CreateTaskError(signInMessage, textAlign: TextAlign.center),
        LinagoraButton(
          key: actionKey,
          label: isSignedOut ? l10n.connect : l10n.retry,
          onPressed: isSignedOut
              ? ref.read(createTaskControllerProvider(formId).notifier).connect
              : () => ref.invalidate(taskDestinationsProvider),
        ),
      ],
    );
  }
}
