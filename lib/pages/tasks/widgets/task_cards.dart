import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:twake_chat/domain/tasks/entities/task_link.dart';
import 'package:twake_chat/domain/tasks/policy/task_link_policy.dart';
import 'package:twake_chat/pages/tasks/widgets/task_card.dart';
import 'package:twake_chat/providers/task_board_provider.dart';
import 'package:twake_chat/providers/tasks_url_provider.dart';

class TaskCards extends ConsumerWidget {
  const TaskCards({super.key, required this.text});

  final String text;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tasksUrl = ref.watch(tasksUrlProvider);
    if (tasksUrl == null) return const SizedBox.shrink();
    final links = const TaskLinkPolicy().linksIn(text, tasksUrl: tasksUrl);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final link in links)
          _LinkedTask(key: ValueKey((link.boardId, link.taskKey)), link: link),
      ],
    );
  }
}

class _LinkedTask extends ConsumerWidget {
  const _LinkedTask({super.key, required this.link});

  static const _gap = 8.0;

  final TaskLink link;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final board = ref
        .watch(taskBoardProvider(link.boardId))
        .when(
          data: (board) => board,
          error: (_, _) => null,
          loading: () => null,
        );
    final task = board?.tasksByKey[link.taskKey];
    if (board == null || task == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: _gap),
      child: TaskCard(
        task: task,
        status: board.sectionNameOf(task),
        url: link.url,
      ),
    );
  }
}
