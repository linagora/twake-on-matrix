import 'dart:async';

import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/chat_backup/datasources/chat_backup_datasource.dart';
import 'package:twake_chat/data/chat_backup/datasources_impl/chat_backup_datasource_impl.provider.dart';
import 'package:twake_chat/domain/profile/entities/account_profile.dart';
import 'package:twake_chat/domain/profile/usecases/fetch_own_profile_usecase.provider.dart';
import 'package:twake_chat/providers/active_user_id_provider.dart';
import 'package:twake_chat/providers/report_failure_provider.dart';

part 'settings_state_providers.g.dart';

/// Profile of an account, kept for the whole session: the Settings tab is
/// disposed when another tab is active, and must show the loaded name and
/// avatar again on its first frame. A refresh, failed or not, keeps the
/// previous value.
@Riverpod(keepAlive: true)
class OwnProfileController extends _$OwnProfileController {
  @override
  Future<AccountProfile?> build(String userId) async {
    // Before any await: the screen may be gone when the lookup ends.
    // Read, not watched: the use case follows the active client, and an entry
    // of another account must not look itself up again through it.
    final useCase = ref.read(fetchOwnProfileUseCaseProvider);
    return useCase.execute(userId);
  }

  void refresh() => ref.invalidateSelf();

  void setUploaded(AccountProfile profile) => state = AsyncData(profile);
}

/// Whether the chat backup needs to be set up: `true` to show the switch off,
/// `false` when the backup is on, `null` when the state is unknown (encryption
/// disabled, an error, no answer in time). Kept for the whole session. The
/// state belongs to one account: a refresh keeps the previous value, an
/// account change starts loading again.
@Riverpod(keepAlive: true)
class ChatBackupStateController extends _$ChatBackupStateController {
  /// How long the backup row waits for the check before it shows the switch
  /// again.
  static const checkTimeout = Duration(seconds: 10);

  String? _owner;
  AsyncValue<bool?> _settled = const AsyncLoading();

  @override
  AsyncValue<bool?> build() {
    final userId = ref.watch(activeUserIdProvider);
    final datasource = ref.watch(chatBackupDatasourceProvider);
    if (userId != _owner) {
      _owner = userId;
      _settled = const AsyncLoading();
    }
    if (userId != null) unawaited(_check(ref, datasource));
    // Unknown so far: the row shows it is checking, not an off switch.
    return _settled.value == null ? const AsyncLoading() : _settled;
  }

  void refresh() => ref.invalidateSelf();

  /// [buildRef] is the ref of the build that started the check: once the
  /// provider rebuilt, the answer of that older check is dropped.
  Future<void> _check(Ref buildRef, ChatBackupDatasource datasource) async {
    final report = buildRef.read(reportFailureProvider);
    final check = datasource.needsBackup();
    const what = 'ChatBackupStateController::build() - check failed';
    try {
      _settle(buildRef, await check.timeout(checkTimeout));
    } on TimeoutException {
      // Offline or a first sync that does not end: the switch is shown again.
      // A result that arrives later still updates it; a late error is
      // reported, because the timeout no longer forwards it.
      _settle(buildRef, _settled.value);
      unawaited(
        check.then(
          (needsBackup) => _settle(buildRef, needsBackup),
          onError: (Object error, StackTrace stackTrace) =>
              report(error, stackTrace, what),
        ),
      );
    } catch (error, stackTrace) {
      report(error, stackTrace, what);
      _settle(buildRef, _settled.value);
    }
  }

  void _settle(Ref buildRef, bool? needsBackup) {
    if (!buildRef.mounted) return;
    state = _settled = AsyncData(needsBackup);
  }
}
