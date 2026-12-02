import 'dart:async';

import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/domain/chat_backup/usecases/check_chat_backup_usecase.provider.dart';
import 'package:twake_chat/domain/profile/entities/account_profile.dart';
import 'package:twake_chat/domain/profile/usecases/fetch_own_profile_usecase.provider.dart';
import 'package:twake_chat/providers/report_failure_provider.dart';

part 'settings_state_providers.g.dart';

/// Profile of an account, kept for the whole session: the Settings tab is
/// disposed when another tab is active, and must show the loaded name and
/// avatar again on its first frame. A refresh, failed or not, keeps the
/// previous value.
@Riverpod(keepAlive: true)
class OwnProfileController extends _$OwnProfileController {
  /// Set while the lookup of the current build runs: newer than its answer.
  AccountProfile? _uploaded;

  @override
  Future<AccountProfile?> build(String userId) async {
    _uploaded = null;
    // Before any await: the screen may be gone when the lookup ends.
    // Read, not watched: the use case follows the active client, and an entry
    // of another account must not look itself up again through it.
    final useCase = ref.read(fetchOwnProfileUseCaseProvider);
    final profile = await useCase.execute(userId);
    return _uploaded ?? profile;
  }

  void refresh() => ref.invalidateSelf();

  void setUploaded(AccountProfile profile) {
    _uploaded = profile;
    state = AsyncData(profile);
  }
}

/// Whether the chat backup of an account needs to be set up: `true` to show
/// the switch off, `false` when the backup is on, `null` when the state is
/// unknown (encryption disabled, an error, no answer in time). Kept for the
/// whole session. A refresh keeps the previous value of the same account.
@Riverpod(keepAlive: true)
class ChatBackupStateController extends _$ChatBackupStateController {
  /// How long the backup row waits for the check before it shows the switch
  /// again.
  static const checkTimeout = Duration(seconds: 10);

  @override
  Future<bool?> build(String userId) async {
    // Before any await: [buildRef] tells later that no rebuild came in
    // between. Read, not watched: the use case follows the active client, and
    // an entry of another account must not check again through it.
    final buildRef = ref;
    final useCase = ref.read(checkChatBackupUseCaseProvider);
    final report = ref.read(reportFailureProvider);
    final previous = state.value;
    final check = useCase.execute();
    void fail(Object error, StackTrace stackTrace) => report(
      error,
      stackTrace,
      'ChatBackupStateController::build() - check failed',
    );
    try {
      return await check.timeout(checkTimeout);
    } on TimeoutException {
      // Offline or a first sync that does not end: the switch is shown again.
      // A result that arrives later still updates it; a late error is
      // reported, because the timeout no longer forwards it.
      unawaited(
        check.then((needsBackup) {
          if (buildRef.mounted) state = AsyncData(needsBackup);
        }, onError: fail),
      );
      return previous;
    } catch (error, stackTrace) {
      fail(error, stackTrace);
      return previous;
    }
  }

  void refresh() => ref.invalidateSelf();
}
