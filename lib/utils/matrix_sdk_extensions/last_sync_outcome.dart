import 'package:matrix/matrix.dart';
import 'package:twake_chat/utils/offline_failure.dart';

abstract interface class LastSyncOutcome {
  bool get lastSyncFailedOffline;
}

bool? syncFailedOffline(SyncStatusUpdate update) => switch (update.status) {
  SyncStatus.waitingForResponse || SyncStatus.processing => null,
  SyncStatus.cleaningUp || SyncStatus.finished => false,
  SyncStatus.error => switch (update.error?.exception) {
    final Object error => isOfflineFailure(error),
    null => false,
  },
};
