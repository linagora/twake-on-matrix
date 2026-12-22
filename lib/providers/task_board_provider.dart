import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/domain/tasks/entities/task_board.dart';
import 'package:twake_chat/domain/tasks/exceptions/tasks_exception.dart';
import 'package:twake_chat/domain/tasks/usecases/read_task_board_usecase.provider.dart';
import 'package:twake_chat/providers/active_user_id_provider.dart';
import 'package:twake_chat/providers/clock_provider.dart';
import 'package:twake_chat/providers/drive_session_provider.dart';

part 'task_board_provider.g.dart';

const taskBoardFreshness = Duration(minutes: 1);

@Riverpod(keepAlive: true)
Future<TaskBoard> taskBoard(Ref ref, String boardId) async {
  ref.watch(activeUserIdProvider);
  final now = ref.watch(clockProvider);
  DateTime? readAt;
  var isSignedOut = false;
  ref.listen(driveSessionProvider, (previous, session) {
    final signsIn = previous == null && session != null;
    if (isSignedOut && signsIn) ref.invalidateSelf();
  });
  ref.onAddListener(() {
    final last = readAt;
    if (last == null || now().difference(last) < taskBoardFreshness) return;
    readAt = null;
    Future.microtask(() {
      if (ref.mounted) ref.invalidateSelf();
    });
  });
  try {
    return await ref.watch(readTaskBoardUseCaseProvider).execute(boardId);
  } on TasksSignedOut {
    isSignedOut = true;
    rethrow;
  } finally {
    readAt = now();
  }
}
