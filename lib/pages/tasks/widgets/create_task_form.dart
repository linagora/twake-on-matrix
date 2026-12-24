import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:twake_chat/domain/tasks/entities/created_task.dart';
import 'package:twake_chat/domain/tasks/entities/task_board.dart';
import 'package:twake_chat/domain/tasks/entities/task_destination.dart';
import 'package:twake_chat/domain/tasks/entities/task_draft.dart';
import 'package:twake_chat/domain/tasks/exceptions/tasks_exception.dart';
import 'package:twake_chat/domain/tasks/policy/task_draft_policy.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/tasks/create_task_controller.dart';
import 'package:twake_chat/pages/tasks/create_task_state.dart';
import 'package:twake_chat/pages/tasks/widgets/create_task_notice.dart';
import 'package:twake_chat/providers/task_board_provider.dart';

class CreateTaskForm extends ConsumerStatefulWidget {
  const CreateTaskForm({
    super.key,
    required this.draft,
    required this.destinations,
    required this.onCreated,
  });

  static const titleKey = ValueKey('create_task_title');
  static const boardKey = ValueKey('create_task_board');
  static const sectionKey = ValueKey('create_task_section');
  static const descriptionKey = ValueKey('create_task_description');
  static const createKey = ValueKey('create_task_create');

  final TaskDraft draft;
  final List<TaskDestination> destinations;
  final ValueChanged<CreatedTask> onCreated;

  @override
  ConsumerState<CreateTaskForm> createState() => _CreateTaskFormState();
}

class _CreateTaskFormState extends ConsumerState<CreateTaskForm> {
  static const _gap = 16.0;
  static const _descriptionLines = 6;
  static const _spinnerSize = 20.0;

  late final _title = TextEditingController(text: widget.draft.title);
  late final _description = TextEditingController(
    text: widget.draft.description,
  );
  late String _boardId = widget.destinations.first.boardId;
  String? _sectionId;

  @override
  void dispose() {
    _title.dispose();
    _description.dispose();
    super.dispose();
  }

  Future<void> _create(TaskBoard board) async {
    final onCreated = widget.onCreated;
    final task = await ref
        .read(createTaskControllerProvider.notifier)
        .submit(
          TaskDraft(title: _title.text, description: _description.text),
          boardId: board.id,
          sectionId: _sectionOf(board)?.id,
        );
    if (task == null) return;
    if (mounted) Navigator.of(context).pop();
    onCreated(task);
  }

  TaskSection? _sectionOf(TaskBoard board) =>
      board.sections.where((section) => section.id == _sectionId).firstOrNull ??
      board.defaultSection;

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context)!;
    final state = ref.watch(createTaskControllerProvider);
    final isBusy = state is! CreateTaskEditing;
    final reading = ref.watch(taskBoardProvider(_boardId));
    final board = reading.isLoading ? null : reading.value;
    final boardError = reading.isLoading ? null : reading.error;
    final failure = state is CreateTaskEditing ? state.failure : null;
    final isSignedOut =
        failure is TasksSignedOut || boardError is TasksSignedOut;
    final canCreate = board != null && !isBusy && _title.text.trim().isNotEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      spacing: _gap,
      children: [
        TextField(
          key: CreateTaskForm.titleKey,
          controller: _title,
          enabled: !isBusy,
          maxLength: TaskDraftPolicy.maxTitleLength,
          minLines: 1,
          maxLines: 3,
          textCapitalization: TextCapitalization.sentences,
          decoration: InputDecoration(labelText: l10n.taskTitle),
          onChanged: (_) => setState(() {}),
        ),
        _picker(
          key: CreateTaskForm.boardKey,
          label: l10n.taskBoard,
          value: _boardId,
          choices: [
            for (final destination in widget.destinations)
              (destination.boardId, destination.name),
          ],
          onChanged: isBusy
              ? null
              : (boardId) => setState(() {
                  _boardId = boardId;
                  _sectionId = null;
                }),
        ),
        if (board != null && board.sections.isNotEmpty)
          _picker(
            key: CreateTaskForm.sectionKey,
            label: l10n.taskSection,
            value: _sectionOf(board)?.id,
            choices: [
              for (final section in board.sections) (section.id, section.name),
            ],
            onChanged: isBusy
                ? null
                : (sectionId) => setState(() => _sectionId = sectionId),
          ),
        TextField(
          key: CreateTaskForm.descriptionKey,
          controller: _description,
          enabled: !isBusy,
          maxLength: TaskDraftPolicy.maxDescriptionLength,
          buildCounter: _noCounter,
          minLines: 2,
          maxLines: _descriptionLines,
          textCapitalization: TextCapitalization.sentences,
          decoration: InputDecoration(labelText: l10n.description),
        ),
        if (failure != null && !isSignedOut)
          _problem(_messageOf(l10n, failure)),
        if (boardError != null && !isSignedOut) ...[
          _problem(l10n.taskBoardUnreadable),
          LinagoraButton(
            label: l10n.retry,
            variant: LinagoraButtonVariant.text,
            onPressed: () => ref.invalidate(taskBoardProvider(_boardId)),
          ),
        ],
        if (isSignedOut)
          const CreateTaskNotice(problem: CreateTaskProblem.signedOut)
        else
          LinagoraButton(
            key: CreateTaskForm.createKey,
            label: l10n.create,
            iconWidget: isBusy
                ? const SizedBox.square(
                    dimension: _spinnerSize,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : null,
            onPressed: canCreate ? () => _create(board) : null,
          ),
      ],
    );
  }

  String _messageOf(L10n l10n, TasksException failure) => switch (failure) {
    TasksSignedOut() => l10n.connectTasksExplanation,
    TasksAccessDenied() => l10n.taskBoardRefused,
    TasksRequestFailed() => l10n.taskNotCreated,
  };

  Widget _problem(String message) => Semantics(
    liveRegion: true,
    child: Text(
      message,
      style: LinagoraTextStyle.material().bodyMedium4.copyWith(
        color: Theme.of(context).colorScheme.error,
      ),
    ),
  );

  Widget? _noCounter(
    BuildContext context, {
    required int currentLength,
    required bool isFocused,
    required int? maxLength,
  }) => null;

  Widget _picker({
    required ValueKey<String> key,
    required String label,
    required String? value,
    required List<(String, String)> choices,
    required ValueChanged<String>? onChanged,
  }) => KeyedSubtree(
    key: key,
    child: DropdownButtonFormField<String>(
      key: ValueKey((key.value, value)),
      initialValue: value,
      isExpanded: true,
      decoration: InputDecoration(labelText: label),
      items: [
        for (final (id, name) in choices)
          DropdownMenuItem(
            value: id,
            child: Text(name, overflow: TextOverflow.ellipsis),
          ),
      ],
      onChanged: onChanged == null
          ? null
          : (choice) {
              if (choice != null) onChanged(choice);
            },
    ),
  );
}
