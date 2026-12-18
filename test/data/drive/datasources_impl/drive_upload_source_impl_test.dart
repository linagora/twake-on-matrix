import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/data/drive/datasources_impl/drive_upload_source.provider.dart';
import 'package:twake_chat/data/drive/datasources_impl/drive_upload_source_impl.dart';
import 'package:twake_chat/domain/drive/entities/drive_save_outcome.dart';
import 'package:twake_chat/domain/drive/services/drive_run.dart';
import 'package:twake_drive_picker/core.dart' show WorkplaceIntent;
import 'package:twake_drive_picker/ui.dart';

import '../../../domain/drive/support/fake_drive_save.dart';

class _FakeUploader implements DriveHeadlessUploader {
  final runs = <_FakeRun>[];

  @override
  DriveUploadRun start(
    WorkplaceIntent intent,
    DriveUploadFile file, {
    DriveRunTimeouts timeouts = const DriveRunTimeouts(),
  }) {
    final run = _FakeRun(intent, file);
    runs.add(run);
    return run;
  }
}

class _FakeRun implements DriveUploadRun {
  _FakeRun(this.intent, this.file);

  final WorkplaceIntent intent;
  final DriveUploadFile file;
  final ended = Completer<DriveUploadOutcome>();
  var cancels = 0;
  Exception? cancelError;

  @override
  Future<DriveUploadOutcome> get outcome => ended.future;

  @override
  Future<void> cancel() async {
    cancels++;
    if (cancelError case final error?) throw error;
  }
}

void main() {
  late _FakeUploader uploader;
  late DriveRunCancellation cancellation;

  setUp(() {
    uploader = _FakeUploader();
    cancellation = DriveRunCancellation();
  });

  Future<DriveSaveOutcome> upload() => DriveUploadSourceImpl(uploader).upload(
    photoFile,
    intent: driveIntent('intent-1'),
    cancellation: cancellation,
  );

  Future<DriveSaveOutcome> uploadEndingWith(DriveUploadOutcome outcome) {
    final uploading = upload();
    uploader.runs.single.ended.complete(outcome);
    return uploading;
  }

  test('sends the file to the Chat folder of Drive', () async {
    final outcome = await uploadEndingWith(
      const DriveUploadSaved(fileId: 'file-1', name: 'photo (1).png'),
    );

    expect((outcome as DriveSaved).file, savedPhoto);
    final run = uploader.runs.single;
    expect(run.intent.intentId, 'intent-1');
    expect(run.intent.intentUrl, driveIntent('intent-1').intentUrl);
    expect(run.file.path, photoFile.path);
    expect(run.file.name, photoFile.name);
    expect(run.file.mimeType, photoFile.mimeType);
    expect(run.file.folderId, 'io.cozy.apps/chat');
    expect(run.cancels, 0);
  });

  test('an unknown outcome stays unknown and is not sent again', () async {
    final outcome = await uploadEndingWith(const DriveUploadUnknown());

    expect(outcome, isA<DriveSaveUnknown>());
    expect(uploader.runs, hasLength(1));
  });

  for (final (failure, expected) in [
    (DriveUploadFailure.fileUnreadable, DriveSaveFailure.attachmentUnavailable),
    (DriveUploadFailure.tooLarge, DriveSaveFailure.tooLarge),
    (DriveUploadFailure.pageLoad, DriveSaveFailure.driveUnreachable),
    (DriveUploadFailure.readyTimeout, DriveSaveFailure.driveUnreachable),
    (DriveUploadFailure.idleTimeout, DriveSaveFailure.driveUnreachable),
    (DriveUploadFailure.rendererGone, DriveSaveFailure.driveUnreachable),
    (DriveUploadFailure.driveFull, DriveSaveFailure.driveFull),
    (DriveUploadFailure.rejected, DriveSaveFailure.rejected),
  ]) {
    test('${failure.name} is not saved: ${expected.name}', () async {
      final outcome = await uploadEndingWith(DriveUploadFailed(failure));

      expect((outcome as DriveNotSaved).failure, expected);
      expect(uploader.runs, hasLength(1));
    });
  }

  test('a cancelled run cancels the upload and waits for its end', () async {
    var isEnded = false;
    final uploading = upload().whenComplete(() => isEnded = true);

    cancellation.cancel();
    await pumpEventQueue();

    expect(uploader.runs.single.cancels, 1);
    expect(isEnded, isFalse);
    uploader.runs.single.ended.complete(
      const DriveUploadFailed(DriveUploadFailure.cancelled),
    );
    expect(await uploading, isA<DriveSaveCancelled>());
  });

  test(
    'a cancel the upload page refuses still ends with its outcome',
    () async {
      final uploading = upload();
      uploader.runs.single.cancelError = Exception('page gone');

      cancellation.cancel();
      await pumpEventQueue();
      uploader.runs.single.ended.complete(
        const DriveUploadFailed(DriveUploadFailure.cancelled),
      );

      expect(await uploading, isA<DriveSaveCancelled>());
    },
  );

  test('the provider sends through the headless Drive page', () {
    expect(
      ProviderContainer.test(
        retry: (_, _) => null,
      ).read(driveUploadSourceProvider),
      isA<DriveUploadSourceImpl>(),
    );
  });

  test('a run cancelled before the upload opens no page', () async {
    cancellation.cancel();

    expect(await upload(), isA<DriveSaveCancelled>());
    expect(uploader.runs, isEmpty);
  });
}
