import 'package:flutter/material.dart';
import 'package:twake_chat/domain/tasks/entities/created_task.dart';
import 'package:twake_chat/domain/tasks/entities/task_draft.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/tasks/widgets/create_task_sheet.dart';
import 'package:twake_chat/utils/adaptive_bottom_sheet.dart';
import 'package:twake_chat/utils/twake_snackbar.dart';
import 'package:twake_chat/utils/url_launcher.dart';
import 'package:twake_chat/widgets/twake_components/twake_toast/twake_toast.dart';

class CreateTaskFlow {
  const CreateTaskFlow();

  Future<void> run(
    BuildContext context, {
    TaskDraft draft = const TaskDraft(),
    ValueChanged<CreatedTask>? onCreated,
  }) => showAdaptiveBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (_) => CreateTaskSheet(
      draft: draft,
      onCreated: (task) {
        onCreated?.call(task);
        if (context.mounted) _tell(context, task);
      },
    ),
  );

  void _tell(BuildContext context, CreatedTask task) {
    final l10n = L10n.of(context)!;
    TwakeSnackBar.show(
      context,
      task.isDescribed ? l10n.taskCreated : l10n.taskCreatedWithoutDescription,
      kind: task.isDescribed ? TwakeToastKind.success : TwakeToastKind.error,
      action: TwakeToastAction(
        label: l10n.openTask,
        onPressed: () =>
            UrlLauncher(context, url: task.url.toString()).launchUrl(),
      ),
    );
  }
}
