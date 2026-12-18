import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:twake_chat/config/app_config.dart';
import 'package:twake_chat/config/go_routes/app_routes.dart';
import 'package:twake_chat/domain/thread/entities/movable_message.dart';
import 'package:twake_chat/domain/thread/exceptions/move_to_thread_exception.dart';
import 'package:twake_chat/domain/thread/policy/move_to_thread_policy.dart';
import 'package:twake_chat/domain/thread/services/thread_moves_in_flight.provider.dart';
import 'package:twake_chat/domain/thread/usecases/move_message_to_thread_usecase.provider.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/utils/dialog/twake_dialog.dart';
import 'package:twake_chat/utils/platform_infos.dart';
import 'package:twake_chat/utils/twake_snackbar.dart';

mixin MoveToThreadMixin<T extends ConsumerStatefulWidget> on ConsumerState<T> {
  bool canMoveToThread(MovableMessage message) => MoveToThreadPolicy(
    threadsEnabled: AppConfig.threadsEnabled,
  ).allows(message);

  Future<void> moveToThreadAction(
    MovableMessage message, {
    required Map<String, Object?> Function() content,
  }) async {
    final moves = ref.read(threadMovesInFlightProvider);
    if (!moves.begin(message)) return;
    try {
      await _moveAfterConfirmation(message, content);
    } finally {
      moves.end(message);
    }
  }

  Future<void> _moveAfterConfirmation(
    MovableMessage message,
    Map<String, Object?> Function() content,
  ) async {
    if (!await _confirmMove()) return;
    try {
      final threadRootId = await ref
          .read(moveMessageToThreadUseCaseProvider)
          .execute(message, content: content());
      _openThread(message.roomId, threadRootId);
    } on MoveToThreadOriginalKeptException catch (e) {
      _showError((l10n) => l10n.moveToThreadOriginalKept);
      _openThread(message.roomId, e.threadRootId);
    } on Exception {
      _showError((l10n) => l10n.moveToThreadFailed);
    }
  }

  Future<bool> _confirmMove() async {
    final l10n = L10n.of(context)!;
    final result = await showConfirmAlertDialog(
      context: context,
      title: l10n.moveToThreadConfirmationTitle,
      message: l10n.moveToThreadConfirmationMessage,
      okLabel: l10n.move,
      cancelLabel: l10n.cancel,
      showCloseButton: PlatformInfos.isDesktop,
    );
    return result == ConfirmResult.ok && mounted;
  }

  void openMovedThread(String roomId, String threadRootId) =>
      ThreadRoute(roomid: roomId, rootid: threadRootId).push<void>(context);

  void _openThread(String roomId, String threadRootId) {
    if (!mounted) return;
    openMovedThread(roomId, threadRootId);
  }

  void _showError(String Function(L10n l10n) message) {
    if (!mounted) return;
    TwakeSnackBar.show(context, message(L10n.of(context)!));
  }
}
