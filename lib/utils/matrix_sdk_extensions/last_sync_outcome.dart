import 'package:matrix/matrix.dart';
import 'package:twake_chat/utils/offline_failure.dart';

abstract interface class LastSyncOutcome {
  /// Kept while the SDK retries: a retry reports waitingForResponse first.
  bool get lastSyncFailedOffline;
}

/// Whether [update] ends a sync that could not reach the server; `null` while
/// the sync runs.
bool? syncFailedOffline(SyncStatusUpdate update) => switch (update.status) {
  SyncStatus.waitingForResponse || SyncStatus.processing => null,
  SyncStatus.cleaningUp || SyncStatus.finished => false,
  SyncStatus.error => switch (update.error?.exception) {
    final Object error => isOfflineFailure(error),
    null => false,
  },
};
