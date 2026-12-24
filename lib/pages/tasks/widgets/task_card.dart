import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:twake_chat/domain/tasks/entities/task_board.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';
import 'package:twake_chat/utils/url_launcher.dart';

class TaskCard extends StatelessWidget {
  const TaskCard({
    super.key,
    required this.task,
    required this.status,
    required this.url,
  });

  static const _width = 400.0;
  static const _borderRadius = 16.0;
  static const _padding = EdgeInsets.fromLTRB(14, 14, 14, 6);
  static const _iconGap = 12.0;
  static const _lineGap = 4.0;

  final TaskSummary task;
  final String? status;
  final Uri url;

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context)!;
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final textTheme = theme.extension<LinagoraTextThemeExtension>()!;
    final dueDate = task.dueDate;
    final details = [
      ?status,
      if (task.assignees.isNotEmpty) task.assignees.join(', '),
      if (dueDate != null)
        l10n.taskDue(
          DateFormat.yMMMd(
            Localizations.localeOf(context).toString(),
          ).format(dueDate),
        ),
    ];

    return Container(
      width: _width,
      padding: _padding,
      decoration: BoxDecoration(
        color: colorScheme.surface,
        borderRadius: BorderRadius.circular(_borderRadius),
        border: Border.all(color: colorScheme.outlineVariant),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                task.isDone ? Icons.check_circle : Icons.circle_outlined,
                color: task.isDone
                    ? colorScheme.primary
                    : colorScheme.onSurfaceVariant,
              ),
              const SizedBox(width: _iconGap),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: _lineGap,
                  children: [
                    Text(
                      task.isDone
                          ? '${task.key} · ${l10n.taskCompleted}'
                          : task.key,
                      style: textTheme.bodyMedium3.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                    Text(
                      task.title,
                      style: textTheme.titleSemibold.copyWith(
                        color: colorScheme.onSurface,
                      ),
                    ),
                    for (final detail in details)
                      Text(
                        detail,
                        style: textTheme.bodyMedium4.copyWith(
                          color: colorScheme.onSurface,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
          Center(
            child: LinagoraButton(
              label: l10n.openTask,
              icon: Icons.task_alt,
              size: ResponsiveUtils().isMobile(context)
                  ? LinagoraButtonSize.xs
                  : LinagoraButtonSize.m,
              variant: LinagoraButtonVariant.text,
              onPressed: () =>
                  UrlLauncher(context, url: url.toString()).launchUrl(),
            ),
          ),
        ],
      ),
    );
  }
}
