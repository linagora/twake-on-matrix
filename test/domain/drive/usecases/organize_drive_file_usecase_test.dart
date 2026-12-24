import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/domain/drive/entities/drive_move_request.dart';
import 'package:twake_chat/domain/drive/entities/drive_organize_outcome.dart';
import 'package:twake_chat/domain/drive/entities/drive_save_outcome.dart';
import 'package:twake_chat/domain/drive/entities/drive_session.dart';
import 'package:twake_chat/domain/drive/exceptions/drive_exception.dart';
import 'package:twake_chat/domain/drive/exceptions/drive_folder_picker_failed.dart';
import 'package:twake_chat/domain/drive/exceptions/drive_save_exception.dart';
import 'package:twake_chat/domain/drive/services/drive_run.dart';
import 'package:twake_chat/domain/drive/sources/drive_file_intent_source.dart';
import 'package:twake_chat/domain/drive/usecases/organize_drive_file_usecase.dart';

import '../support/fake_drive_save.dart';

void main() {
  const moved = DriveOrganized(
    DriveOrganizedFile(name: 'photo (1).png', path: '/Work/photo (1).png'),
    count: 2,
  );
  const savedReport = DriveSavedFile(fileId: 'file-2', name: 'report.pdf');
  late FakeFileIntentSource intents;
  late List<DriveMoveRequest> requests;
  late Future<DriveOrganizeOutcome> Function() onChoose;
  late Future<DriveSession> Function() onObtain;
  late DriveRun run;

  setUp(() {
    intents = FakeFileIntentSource();
    requests = [];
    onChoose = () async => moved;
    onObtain = () async => driveSession('first');
    run = DriveRun(
      obtainSession: () => onObtain(),
      renewSession: () async => driveSession('renewed'),
    );
  });

  Future<DriveOrganizeOutcome> organize() =>
      OrganizeDriveFileUseCase(intents).execute(
        [savedPhoto, savedReport],
        run: run,
        chooseFolder: (request) {
          requests.add(request);
          return onChoose();
        },
      );

  test('asks one folder for all the saved files', () async {
    expect(await organize(), same(moved));
    expect(intents.actions, [DriveFileIntentAction.move]);
    expect(intents.sessions, [driveSession('first')]);
    expect(requests, [
      DriveMoveRequest(
        intent: driveIntent('intent-1'),
        fileIds: [savedPhoto.fileId, savedReport.fileId],
      ),
    ]);
  });

  for (final outcome in const <DriveOrganizeOutcome>[
    DriveOrganizeCancelled(),
    DriveOrganizeFailed(DriveFolderPickerFailed()),
  ]) {
    test('gives back $outcome', () async {
      onChoose = () async => outcome;
      expect(await organize(), same(outcome));
    });
  }

  Matcher failedWith(Exception cause) => isA<DriveOrganizeFailed>().having(
    (failed) => failed.cause,
    'cause',
    cause,
  );
  final causes = <Exception, Matcher>{
    const DriveSignInCancelled(): isA<DriveOrganizeCancelled>(),
    const DriveSessionSuperseded(): isA<DriveOrganizeCancelled>(),
    const DriveOffline(): failedWith(const DriveOffline()),
    const DriveServiceMissing(): failedWith(const DriveServiceMissing()),
    const FormatException(): failedWith(const FormatException()),
  };
  for (final MapEntry(key: cause, value: expected) in causes.entries) {
    test('shows no folders when the session fails with $cause', () async {
      onObtain = () async => throw cause;
      expect(await organize(), expected);
      expect(requests, isEmpty);
    });

    test('shows no folders when the intent fails with $cause', () async {
      intents.onCreate = () async => throw cause;
      expect(await organize(), expected);
      expect(requests, isEmpty);
    });
  }

  test('a run cancelled while the user is choosing ends at once', () async {
    onChoose = () => Completer<DriveOrganizeOutcome>().future;
    final organizing = organize();
    await pumpEventQueue();
    expect(requests, hasLength(1));

    run.cancellation.cancel();

    expect(await organizing, isA<DriveOrganizeCancelled>());
  });
}
