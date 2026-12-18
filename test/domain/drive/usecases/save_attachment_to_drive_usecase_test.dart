import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/domain/drive/entities/drive_attachment_file.dart';
import 'package:twake_chat/domain/drive/entities/drive_intent.dart';
import 'package:twake_chat/domain/drive/services/drive_run.dart';
import 'package:twake_chat/domain/drive/entities/drive_save_outcome.dart';
import 'package:twake_chat/domain/drive/entities/drive_session.dart';
import 'package:twake_chat/domain/drive/exceptions/drive_exception.dart';
import 'package:twake_chat/domain/drive/exceptions/drive_save_exception.dart';
import 'package:twake_chat/domain/drive/sources/drive_file_intent_source.dart';
import 'package:twake_chat/domain/drive/usecases/save_attachment_to_drive_usecase.dart';

import '../support/fake_drive_save.dart';

Matcher _notSaved(DriveSaveFailure failure) =>
    isA<DriveNotSaved>().having((o) => o.failure, 'failure', failure);

void main() {
  late FakeAttachmentSource attachments;
  late FakeFileIntentSource intents;
  late FakeUploadSource uploads;
  late Future<DriveSession> Function() onObtain;
  late Future<DriveSession> Function() onRenew;
  late DriveRun run;
  late int failedReleases;

  setUp(() {
    attachments = FakeAttachmentSource();
    intents = FakeFileIntentSource();
    uploads = FakeUploadSource();
    failedReleases = 0;
    onObtain = () async => driveSession('first');
    onRenew = () async => driveSession('renewed');
    run = DriveRun(
      obtainSession: () => onObtain(),
      renewSession: () => onRenew(),
    );
  });

  Future<DriveSaveOutcome> save() => SaveAttachmentToDriveUseCase(
    attachments: attachments,
    intents: intents,
    uploads: uploads,
  ).execute(photo, run: run, onReleaseFailed: () => failedReleases++);

  test('sends the fetched file to an upload intent and returns the stored '
      'file, then releases the local one', () async {
    uploads.onUpload = () async {
      expect(attachments.released, isEmpty);
      return const DriveSaved(savedPhoto);
    };

    final outcome = await save();

    expect((outcome as DriveSaved).file, savedPhoto);
    expect(attachments.fetched, [photo]);
    expect(attachments.idleLimit, const Duration(seconds: 60));
    expect(intents.actions, [DriveFileIntentAction.upload]);
    expect(intents.sessions, [driveSession('first')]);
    expect(uploads.uploads, [
      (file: photoFile, intent: driveIntent('intent-1')),
    ]);
    expect(attachments.released, [photoFile]);
    expect(failedReleases, 0);
  });

  for (final (cause, failure) in <(Exception, DriveSaveFailure)>[
    (const FormatException(), DriveSaveFailure.attachmentUnavailable),
    (const DriveAttachmentTooLarge(), DriveSaveFailure.tooLarge),
  ]) {
    test(
      'an attachment not fetched for $cause asks nothing of Drive',
      () async {
        attachments.onFetch = () async => throw cause;
        var obtained = false;
        onObtain = () async {
          obtained = true;
          return driveSession('first');
        };

        expect(await save(), _notSaved(failure));
        expect(obtained, isFalse);
        expect(uploads.uploads, isEmpty);
        expect(attachments.released, isEmpty);
      },
    );
  }

  group('before the upload, nothing is sent and the file is released when', () {
    final causes = <Exception, Matcher>{
      const DriveRunCancelled(): isA<DriveSaveCancelled>(),
      const DriveSignInCancelled(): isA<DriveSaveCancelled>(),
      const DriveSessionSuperseded(): isA<DriveSaveCancelled>(),
      const DriveServiceMissing(): _notSaved(DriveSaveFailure.serviceMissing),
      const DriveNotConfigured(): _notSaved(DriveSaveFailure.serviceMissing),
      const DriveAttachmentUnavailable(): _notSaved(
        DriveSaveFailure.attachmentUnavailable,
      ),
      const DriveAttachmentTooLarge(): _notSaved(DriveSaveFailure.tooLarge),
      for (final cause in <Exception>[
        const DriveSignInFailed(DriveSignInFailure.browser),
        const DriveWorkplaceUnknown(),
        const DriveExchangeRejected(),
        const DriveChatAppMissing(),
        const DriveIntentFailed(),
        const DriveRateLimited(),
        const DriveTimedOut(),
        const DriveOffline(),
        const FormatException(),
      ])
        cause: _notSaved(DriveSaveFailure.driveUnreachable),
    };
    for (final MapEntry(key: cause, value: expected) in causes.entries) {
      test('the session fails with $cause', () async {
        onObtain = () async => throw cause;
        expect(await save(), expected);
        expect(uploads.uploads, isEmpty);
        expect(attachments.released, [photoFile]);
      });

      test('the intent fails with $cause', () async {
        intents.onCreate = () async => throw cause;
        expect(await save(), expected);
        expect(uploads.uploads, isEmpty);
        expect(attachments.released, [photoFile]);
      });
    }
  });

  for (final outcome in const <DriveSaveOutcome>[
    DriveNotSaved(DriveSaveFailure.driveFull),
    DriveNotSaved(DriveSaveFailure.rejected),
    DriveSaveUnknown(),
    DriveSaveCancelled(),
  ]) {
    test('an upload that ends in $outcome is sent once and releases the '
        'file', () async {
      uploads.onUpload = () async => outcome;
      expect(await save(), same(outcome));
      expect(uploads.uploads, hasLength(1));
      expect(attachments.released, [photoFile]);
    });
  }

  for (final cause in [const FormatException(), StateError('broken')]) {
    test('an upload that throws $cause surfaces it and releases the '
        'file', () async {
      uploads.onUpload = () async => throw cause;
      await expectLater(save(), throwsA(same(cause)));
      expect(uploads.uploads, hasLength(1));
      expect(attachments.released, [photoFile]);
    });
  }

  test('a release that fails is reported and keeps the outcome', () async {
    attachments.onRelease = () async => throw const FormatException();
    expect(await save(), isA<DriveSaved>());
    expect(failedReleases, 1);
  });

  test('a release that hangs is reported after its limit and keeps the '
      'outcome', () {
    fakeAsync((async) {
      attachments.onRelease = () => Completer<void>().future;
      DriveSaveOutcome? outcome;
      unawaited(save().then((saved) => outcome = saved));

      async.elapse(
        SaveAttachmentToDriveUseCase.releaseLimit -
            const Duration(milliseconds: 1),
      );
      expect(outcome, isNull);

      async.elapse(const Duration(milliseconds: 1));
      expect(outcome, isA<DriveSaved>());
      expect(failedReleases, 1);
    });
  });

  group('cancelled', () {
    test('while fetching: a file that still arrives is released and no '
        'session is asked', () async {
      final fetch = Completer<DriveAttachmentFile>();
      attachments.onFetch = () => fetch.future;
      var obtained = false;
      onObtain = () async {
        obtained = true;
        return driveSession('first');
      };
      final saving = save();

      run.cancellation.cancel();
      expect(attachments.cancellation!.isCancelled, isTrue);
      fetch.complete(photoFile);

      expect(await saving, isA<DriveSaveCancelled>());
      expect(obtained, isFalse);
      expect(attachments.released, [photoFile]);
    });

    test('while fetching: a fetch that stops is no failure', () async {
      final fetch = Completer<DriveAttachmentFile>();
      attachments.onFetch = () => fetch.future;
      final saving = save();

      run.cancellation.cancel();
      fetch.completeError(const FormatException());

      expect(await saving, isA<DriveSaveCancelled>());
    });

    test('while signing in: releases the file without waiting for the '
        'browser', () async {
      final asked = Completer<void>();
      onObtain = () {
        asked.complete();
        return Completer<DriveSession>().future;
      };
      final saving = save();
      await asked.future;

      run.cancellation.cancel();

      expect(await saving, isA<DriveSaveCancelled>());
      expect(intents.actions, isEmpty);
      expect(attachments.released, [photoFile]);
    });

    test('while creating the intent: an intent that comes later is not '
        'used', () async {
      final intent = Completer<DriveIntent>();
      intents.onCreate = () => intent.future;
      final saving = save();
      await pumpEventQueue();
      expect(intents.actions, hasLength(1));

      run.cancellation.cancel();
      expect(await saving, isA<DriveSaveCancelled>());
      intent.complete(driveIntent('late'));
      await pumpEventQueue();

      expect(uploads.uploads, isEmpty);
      expect(attachments.released, [photoFile]);
    });

    test('a refused token is not renewed', () async {
      var renewals = 0;
      onRenew = () async {
        renewals++;
        return driveSession('renewed');
      };
      await save();
      expect(await intents.renewSession!(), driveSession('renewed'));

      run.cancellation.cancel();

      await expectLater(
        intents.renewSession!(),
        throwsA(isA<DriveRunCancelled>()),
      );
      expect(renewals, 1);
    });

    test('while uploading: the upload is told, and the file is released only '
        'when it ends', () async {
      final upload = Completer<DriveSaveOutcome>();
      uploads.onUpload = () => upload.future;
      final saving = save();
      await pumpEventQueue();

      run.cancellation.cancel();
      await pumpEventQueue();
      expect(uploads.cancellation!.isCancelled, isTrue);
      expect(attachments.released, isEmpty);

      upload.complete(const DriveSaveUnknown());
      expect(await saving, isA<DriveSaveUnknown>());
      expect(attachments.released, [photoFile]);
    });
  });
}
