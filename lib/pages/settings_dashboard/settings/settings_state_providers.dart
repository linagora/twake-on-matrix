import 'dart:async';

import 'package:matrix/matrix.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/contact/datasources/matrix_profile_datasource.dart';
import 'package:twake_chat/pages/contacts_tab/providers/matrix_profile_providers.dart';
import 'package:twake_chat/providers/active_matrix_client_provider.dart';
import 'package:twake_chat/providers/report_failure_provider.dart';

part 'settings_state_providers.g.dart';

/// Profile of the active account, kept for the whole session: the Settings tab
/// is disposed when another tab is active, and must show the loaded name and
/// avatar again on its first frame. A refresh keeps the previous value.
@Riverpod(keepAlive: true)
class OwnProfileController extends _$OwnProfileController {
  @override
  Future<MatrixUserProfile?> build(String userId) =>
      ref.watch(matrixProfileDatasourceProvider).fetchProfile(userId);

  void refresh() => ref.invalidateSelf();

  void setUploaded(Profile profile) {
    state = AsyncData(
      MatrixUserProfile(
        matrixId: userId,
        displayName: profile.displayName,
        avatarUrl: profile.avatarUrl?.toString(),
      ),
    );
  }
}

/// Whether the chat backup needs to be set up: `true` to show the switch off,
/// `false` when the backup is on, `null` when the state is unknown (encryption
/// disabled, an error, no answer in time). Kept for the whole session; a
/// refresh keeps the previous value.
@Riverpod(keepAlive: true)
class ChatBackupStateController extends _$ChatBackupStateController {
  /// How long the backup row waits for the check before it shows the switch
  /// again.
  static const checkTimeout = Duration(seconds: 10);

  @override
  Future<bool?> build() async {
    final client = ref.watch(activeMatrixClientProvider);
    final report = ref.read(reportFailureProvider);
    final check = _needsBackup(client);
    const what = 'ChatBackupStateController::build() - check failed';
    try {
      return await check.timeout(checkTimeout);
    } on TimeoutException {
      // Offline or a first sync that does not end: the switch is shown again.
      // A result that arrives later still updates it; a late error is
      // reported, because the timeout no longer forwards it.
      Logs().w('ChatBackupStateController::build() - timed out');
      final previous = state.value;
      unawaited(
        check.then(
          (needsBackup) {
            if (ref.mounted) state = AsyncData(needsBackup);
          },
          onError: (Object error, StackTrace stackTrace) =>
              report(error, stackTrace, what),
        ),
      );
      return previous;
    } catch (error, stackTrace) {
      report(error, stackTrace, what);
      return state.value;
    }
  }

  void refresh() => ref.invalidateSelf();

  Future<bool?> _needsBackup(Client? client) async {
    if (client == null || !client.encryptionEnabled) return null;
    await client.accountDataLoading;
    await client.userDeviceKeysLoading;
    if (client.prevBatch == null) {
      await client.onSync.stream.first;
    }
    final crossSigning =
        await client.encryption?.crossSigning.isCached() ?? false;
    Logs().d("ChatBackupStateController - crossSigning: $crossSigning");
    final needsBootstrap =
        await client.encryption?.keyManager.isCached() == false ||
        client.encryption?.crossSigning.enabled == false ||
        crossSigning == false;
    Logs().d("ChatBackupStateController - needsBootstrap: $needsBootstrap");
    final isUnknownSession = client.isUnknownSession;
    Logs().d("ChatBackupStateController - isUnknownSession: $isUnknownSession");
    return needsBootstrap || isUnknownSession;
  }
}
