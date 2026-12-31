import 'package:twake_chat/domain/drive/exceptions/drive_exception.dart';
import 'package:twake_chat/domain/tasks/exceptions/tasks_exception.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';

class CreateTaskFailureMessage {
  const CreateTaskFailureMessage();

  String of(L10n l10n, TasksException failure) => switch (failure) {
    TasksSignedOut() => l10n.connectTasksExplanation,
    TasksAccessDenied() => l10n.taskBoardRefused,
    TasksRequestFailed() => l10n.taskNotCreated,
    TaskMayExist() => l10n.taskMayExist,
  };

  String? ofSignIn(L10n l10n, DriveException failure) => switch (failure) {
    DriveSignInCancelled() || DriveSessionSuperseded() => null,
    DriveOffline() || DriveTimedOut() => l10n.connectTasksUnreachable,
    DriveRateLimited() => l10n.connectTasksRateLimited,
    DriveSignInFailed(reason: DriveSignInFailure.otherAccount) =>
      l10n.connectTasksOtherAccount,
    DriveSignInFailed() ||
    DriveWorkplaceUnknown() ||
    DriveExchangeRejected() ||
    DriveChatAppMissing() ||
    DriveNotConfigured() ||
    DriveIntentFailed() => l10n.scribeSignInFailed,
  };
}
