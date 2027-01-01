import 'package:twake_chat/domain/drive/entities/drive_intent.dart';
import 'package:twake_chat/domain/drive/entities/drive_session.dart';
import 'package:twake_chat/domain/drive/exceptions/drive_save_exception.dart';
import 'package:twake_chat/domain/drive/sources/drive_file_intent_source.dart';
import 'package:twake_chat/domain/model/call/call_cancellation.dart';

class DriveRunCancellation extends CallCancellation {
  Future<T> guard<T>(Future<T> Function() step) async {
    if (isCancelled) throw const DriveRunCancelled();
    return Future.any([
      step(),
      whenCancelled.then((_) => throw const DriveRunCancelled()),
    ]);
  }
}

class DriveRun {
  DriveRun({
    required Future<DriveSession> Function() obtainSession,
    required Future<DriveSession> Function() renewSession,
  }) : _obtainSession = obtainSession,
       _renewSession = renewSession;

  final Future<DriveSession> Function() _obtainSession;
  final Future<DriveSession> Function() _renewSession;
  final cancellation = DriveRunCancellation();

  Future<DriveIntent> openIntent(
    DriveFileIntentSource intents,
    DriveFileIntentAction action,
  ) async {
    final session = await cancellation.guard(_obtainSession);
    return cancellation.guard(
      () => intents.createFileIntent(
        action,
        session: session,
        renewSession: () => cancellation.guard(_renewSession),
      ),
    );
  }
}
