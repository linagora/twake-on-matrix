import 'dart:async';
import 'dart:collection';
import 'dart:io';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix_api_lite/utils/logs.dart';
import 'package:twake_chat/data/drive/datasources_impl/drive_attachment_source.provider.dart';
import 'package:twake_chat/data/drive/datasources_impl/drive_file_intent_source.provider.dart';
import 'package:twake_chat/data/drive/datasources_impl/drive_upload_source.provider.dart';
import 'package:twake_chat/domain/drive/entities/drive_attachment_file.dart';
import 'package:twake_chat/domain/drive/entities/drive_attachment_ref.dart';
import 'package:twake_chat/domain/drive/entities/drive_intent.dart';
import 'package:twake_chat/domain/drive/entities/drive_save_outcome.dart';
import 'package:twake_chat/domain/drive/entities/drive_session.dart';
import 'package:twake_chat/domain/drive/exceptions/drive_exception.dart';
import 'package:twake_chat/domain/drive/exceptions/drive_save_exception.dart';
import 'package:twake_chat/pages/drive_save/drive_save_controller.dart';
import 'package:twake_chat/pages/drive_save/providers/drive_save_batch.provider.dart';
import 'package:twake_chat/pages/drive_save/states/drive_save_batch.dart';
import 'package:twake_chat/pages/drive_save/states/drive_save_state.dart';
import 'package:twake_chat/providers/drive_session_provider.dart';
import 'package:twake_chat/providers/report_failure_provider.dart';

import '../../domain/drive/support/fake_drive_save.dart';
import '../../providers/fake_active_user_id.dart';

const _alice = '@alice:example.org';
const _bob = '@bob:example.org';
const _album = DriveAttachmentRef(roomId: '!room:example.org', eventId: r'$3');
const _video = DriveAttachmentRef(roomId: '!room:example.org', eventId: r'$4');

class _FakeSession extends DriveSessionNotifier {
  _FakeSession(this._onObtain, this._onRenew);

  final Future<DriveSession> Function() _onObtain;
  final Future<DriveSession> Function() _onRenew;

  @override
  DriveSession? build() => null;

  @override
  Future<DriveSession> obtain() => _onObtain();

  @override
  Future<DriveSession> renew() => _onRenew();
}

void main() {
  late FakeAttachmentSource attachments;
  late FakeFileIntentSource intents;
  late FakeUploadSource uploads;
  late Future<DriveSession> Function() onObtain;
  late int obtains;
  late int renewals;
  late List<String> reports;
  late ProviderContainer container;

  setUp(() {
    attachments = FakeAttachmentSource();
    intents = FakeFileIntentSource();
    uploads = FakeUploadSource();
    onObtain = () async => driveSession('first');
    obtains = 0;
    renewals = 0;
    reports = [];
    container = ProviderContainer.test(
      retry: (_, _) => null,
      overrides: [
        followFakeActiveUserId(),
        driveSessionProvider.overrideWith(
          () => _FakeSession(
            () {
              obtains++;
              return onObtain();
            },
            () async {
              renewals++;
              return driveSession('renewed');
            },
          ),
        ),
        reportFailureProvider.overrideWithValue(
          (error, _, what) => reports.add('$what $error'),
        ),
        driveAttachmentSourceProvider.overrideWithValue(attachments),
        driveFileIntentSourceProvider.overrideWithValue(intents),
        driveUploadSourceProvider.overrideWithValue(uploads),
      ],
    );
  });

  DriveSaveController controller() =>
      container.read(driveSaveControllerProvider.notifier);
  DriveSaveState? stateOf(Object attachment) =>
      container.read(driveSaveControllerProvider)[attachment];
  void switchTo(String? userId) =>
      container.read(fakeActiveUserIdProvider.notifier).switchTo(userId);

  Future<void> savePhotoWhile(FutureOr<void> Function() during) async {
    final upload = Completer<DriveSaveOutcome>();
    uploads.onUpload = () => upload.future;
    final saving = controller().save(photo);
    await pumpEventQueue();
    await during();
    upload.complete(const DriveSaved(savedPhoto));
    await saving;
  }

  Future<void> expectSavedOnRetry() async {
    attachments.onFetch = () async => photoFile;
    uploads.onUpload = () async => const DriveSaved(savedPhoto);
    await controller().save(photo);
    expect(stateOf(photo), const DriveSaveState.saved(savedPhoto));
  }

  group('save', () {
    test('goes from saving to saved', () async {
      final saving = controller().save(photo);
      expect(stateOf(photo), const DriveSaveState.saving());
      await saving;
      expect(stateOf(photo), const DriveSaveState.saved(savedPhoto));
    });

    test('a second save of the same event while one runs does nothing, at '
        'every step', () async {
      final fetch = Completer<DriveAttachmentFile>();
      final session = Completer<DriveSession>();
      final intent = Completer<DriveIntent>();
      final upload = Completer<DriveSaveOutcome>();
      attachments.onFetch = () => fetch.future;
      onObtain = () => session.future;
      intents.onCreate = () => intent.future;
      uploads.onUpload = () => upload.future;

      final saving = controller().save(photo);
      await controller().save(photo);
      fetch.complete(photoFile);
      await pumpEventQueue();
      await controller().save(photo);
      session.complete(driveSession('first'));
      await pumpEventQueue();
      await controller().save(photo);
      intent.complete(driveIntent('intent-1'));
      await pumpEventQueue();
      await controller().save(photo);
      upload.complete(const DriveSaved(savedPhoto));
      await saving;

      expect(attachments.fetched, [photo]);
      expect(uploads.uploads, hasLength(1));
      expect(stateOf(photo), const DriveSaveState.saved(savedPhoto));
    });

    test('files are saved one at a time, in tap order, and a queued file '
        'shows saving', () async {
      final upload = Completer<DriveSaveOutcome>();
      uploads.onUpload = () => upload.future;
      final savingPhoto = controller().save(photo);
      await pumpEventQueue();
      final savingReport = controller().save(report);
      await pumpEventQueue();

      expect(attachments.fetched, [photo]);
      expect(stateOf(report), const DriveSaveState.saving());

      uploads.onUpload = () async =>
          const DriveNotSaved(DriveSaveFailure.driveFull);
      upload.complete(const DriveSaved(savedPhoto));
      await savingPhoto;
      await savingReport;

      expect(attachments.fetched, [photo, report]);
      expect(stateOf(photo), const DriveSaveState.saved(savedPhoto));
      expect(
        stateOf(report),
        const DriveSaveState.notSaved(DriveSaveFailure.driveFull),
      );
    });

    test(
      'a failed save shows its reason, and the user may try again',
      () async {
        attachments.onFetch = () async => throw const FormatException();
        await controller().save(photo);
        expect(
          stateOf(photo),
          const DriveSaveState.notSaved(DriveSaveFailure.attachmentUnavailable),
        );

        await expectSavedOnRetry();
      },
    );

    test('an unknown outcome is shown and not sent again', () async {
      uploads.onUpload = () async => const DriveSaveUnknown();
      FakeAsync().run((async) {
        unawaited(controller().save(photo));
        async.elapse(const Duration(hours: 1));
      });
      expect(stateOf(photo), const DriveSaveState.unconfirmed());
      expect(uploads.uploads, hasLength(1));
    });

    test('a cancelled sign-in shows nothing', () async {
      onObtain = () async => throw const DriveSignInCancelled();
      await controller().save(photo);
      expect(stateOf(photo), isNull);
    });

    test('an upload that throws surfaces, may have stored the file and frees '
        'the event', () async {
      uploads.onUpload = () async => throw const FormatException();
      await expectLater(controller().save(photo), throwsFormatException);
      expect(stateOf(photo), const DriveSaveState.unconfirmed());
      expect(reports, isEmpty);
      await expectSavedOnRetry();
    });

    test('a local file that stays is reported without its name', () async {
      attachments.onRelease = () async =>
          throw FileSystemException('busy', photoFile.path);
      await controller().save(photo);
      expect(stateOf(photo), const DriveSaveState.saved(savedPhoto));
      expect(reports.single, isNot(contains(photoFile.name)));
    });

    test('leaving the chat does not lose the result', () async {
      final chat = container.listen(driveSaveControllerProvider, (_, _) {});
      await savePhotoWhile(() async {
        chat.close();
        await pumpEventQueue();
      });

      expect(stateOf(photo), const DriveSaveState.saved(savedPhoto));
    });
  });

  group('the queue', () {
    Future<void> Function() saveAll(List<DriveAttachmentRef> files) {
      final saves = [for (final file in files) controller().save(file)];
      return () => Future.wait(saves);
    }

    void answerUploadsWith(List<Future<DriveSaveOutcome> Function()> answers) {
      final queue = Queue.of(answers);
      uploads.onUpload = () => queue.removeFirst()();
    }

    test('a file queued, saving or saved is not sent again', () async {
      final upload = Completer<DriveSaveOutcome>();
      uploads.onUpload = () => upload.future;
      final saving = saveAll([photo, report, report, photo]);
      await pumpEventQueue();
      uploads.onUpload = () async => const DriveSaved(savedPhoto);
      upload.complete(const DriveSaved(savedPhoto));
      await saving();
      expect(attachments.fetched, [photo, report]);

      await controller().save(photo);

      expect(stateOf(photo), const DriveSaveState.saved(savedPhoto));
      expect(uploads.uploads, hasLength(2));
    });

    test('an unconfirmed file is sent again only on a tap', () async {
      uploads.onUpload = () async => const DriveSaveUnknown();
      await controller().save(photo);
      expect(uploads.uploads, hasLength(1));

      uploads.onUpload = () async => const DriveSaved(savedPhoto);
      await controller().save(photo);

      expect(uploads.uploads, hasLength(2));
      expect(stateOf(photo), const DriveSaveState.saved(savedPhoto));
    });

    test('an error thrown by one file reaches its caller, leaves it '
        'unconfirmed and the next file is still saved', () async {
      answerUploadsWith([
        () async => throw StateError('broken'),
        () async => const DriveSaved(savedPhoto),
      ]);
      final savingPhoto = controller().save(photo);
      final savingReport = controller().save(report);

      await expectLater(savingPhoto, throwsStateError);
      await savingReport;

      expect(stateOf(photo), const DriveSaveState.unconfirmed());
      expect(stateOf(report), const DriveSaveState.saved(savedPhoto));
    });

    test('closing the sign-in drops the whole queue, and a later tap saves '
        'again', () async {
      onObtain = () async => throw const DriveSignInCancelled();
      await saveAll([photo, report, _album])();

      expect(attachments.fetched, [photo]);
      expect(container.read(driveSaveControllerProvider), isEmpty);
      expect(container.read(driveSaveBatchProvider), isNull);

      onObtain = () async => driveSession('first');
      await controller().save(report);
      expect(stateOf(report), const DriveSaveState.saved(savedPhoto));
    });

    test('an account change cancels the running save, clears the queue and '
        'what was saved', () async {
      await controller().save(photo);
      final upload = Completer<DriveSaveOutcome>();
      uploads.onUpload = () => upload.future;
      final saving = saveAll([report, _album]);
      await pumpEventQueue();

      switchTo(_bob);
      await pumpEventQueue();
      upload.complete(const DriveSaved(savedPhoto));
      await saving();

      expect(uploads.cancellation!.isCancelled, isTrue);
      expect(attachments.fetched, [photo, report]);
      expect(container.read(driveSaveControllerProvider), isEmpty);
      expect(container.read(driveSaveBatchProvider), isNull);

      uploads.onUpload = () async => const DriveSaved(savedPhoto);
      await controller().save(photo);
      expect(uploads.uploads, hasLength(3));
    });

    test('tells one batch once the queue drains; a cancelled file is in no '
        'list', () async {
      final batches = <DriveSaveBatch?>[];
      container.listen(
        driveSaveBatchProvider,
        (_, batch) => batches.add(batch),
      );
      answerUploadsWith([
        () async => const DriveSaved(savedPhoto),
        () async => const DriveNotSaved(DriveSaveFailure.driveFull),
        () async => const DriveSaveUnknown(),
      ]);
      onObtain = () async => obtains > 3
          ? throw const DriveSignInCancelled()
          : driveSession('first');

      await saveAll([photo, report, _album, _video])();
      await pumpEventQueue();

      expect(batches, [
        DriveSaveBatch(
          saved: {photo: savedPhoto},
          failed: {report: DriveSaveFailure.driveFull},
          unconfirmed: [_album],
        ),
      ]);
      expect(stateOf(_video), isNull);
    });

    test('a file tapped again while the queue runs is told once, with its '
        'last result', () async {
      final batches = <DriveSaveBatch?>[];
      container.listen(
        driveSaveBatchProvider,
        (_, batch) => batches.add(batch),
      );
      final reportUpload = Completer<DriveSaveOutcome>();
      answerUploadsWith([
        () async => const DriveNotSaved(DriveSaveFailure.driveFull),
        () => reportUpload.future,
        () async => const DriveSaveUnknown(),
        () async => const DriveSaved(savedPhoto),
      ]);
      final saving = saveAll([photo, report]);
      await pumpEventQueue();

      final retries = saveAll([photo, photo]);
      reportUpload.complete(const DriveSaveUnknown());
      await saving();
      await retries();
      await pumpEventQueue();
      await controller().save(photo);
      await pumpEventQueue();

      expect(
        batches.whereType<DriveSaveBatch>().first,
        const DriveSaveBatch(unconfirmed: [report, photo]),
      );
    });

    test('the same result twice is told twice', () async {
      final batches = <DriveSaveBatch?>[];
      container.listen(
        driveSaveBatchProvider,
        (_, batch) => batches.add(batch),
      );
      uploads.onUpload = () async =>
          const DriveNotSaved(DriveSaveFailure.rejected);
      final failed = DriveSaveBatch(failed: {photo: DriveSaveFailure.rejected});

      await controller().save(photo);
      await pumpEventQueue();
      await controller().save(photo);
      await pumpEventQueue();

      expect(batches, [failed, null, failed]);
    });

    group('a file saved before', () {
      const savedReport = DriveSavedFile(fileId: 'file-2', name: 'report.pdf');
      const savedAlbum = DriveSavedFile(fileId: 'file-3', name: 'album.png');
      late List<DriveSaveBatch?> batches;

      setUp(() async {
        answerUploadsWith([
          () async => const DriveSaved(savedPhoto),
          () async => const DriveSaved(savedReport),
          () async => const DriveSaved(savedAlbum),
        ]);
        await saveAll([photo, report])();
        await pumpEventQueue();
        batches = [];
        container.listen(
          driveSaveBatchProvider,
          (_, batch) => batches.add(batch),
        );
      });

      test('is told again on a tap and not sent again', () async {
        await controller().save(photo);
        await pumpEventQueue();

        expect(batches, [
          null,
          DriveSaveBatch(saved: {photo: savedPhoto}),
        ]);
        expect(stateOf(photo), const DriveSaveState.saved(savedPhoto));
        expect(uploads.uploads, hasLength(2));
      });

      for (final (name, taps, saved) in [
        (
          'in a fully saved album is told in one batch with all its files',
          [photo, report],
          {photo: savedPhoto, report: savedReport},
        ),
        (
          'tapped many times is sent never and told once',
          [photo, photo, photo],
          {photo: savedPhoto},
        ),
      ]) {
        test(name, () async {
          await saveAll(taps)();
          await pumpEventQueue();

          expect(batches, [null, DriveSaveBatch(saved: saved)]);
          expect(uploads.uploads, hasLength(2));
        });
      }

      for (final order in [
        [photo, _album, report],
        [_album, photo, report],
      ]) {
        test('in a partly saved album tapped as $order is told in one batch '
            'with all its files', () async {
          await saveAll(order)();
          await pumpEventQueue();

          expect(batches, [
            null,
            DriveSaveBatch(
              saved: {
                photo: savedPhoto,
                report: savedReport,
                _album: savedAlbum,
              },
            ),
          ]);
          expect(attachments.fetched, [photo, report, _album]);
        });
      }

      test('tapped while another file saves joins the batch of that '
          'file', () async {
        final upload = Completer<DriveSaveOutcome>();
        uploads.onUpload = () => upload.future;
        final saving = controller().save(_album);
        await pumpEventQueue();
        await controller().save(photo);
        await pumpEventQueue();
        expect(batches, [null]);

        upload.complete(const DriveSaved(savedAlbum));
        await saving;
        await pumpEventQueue();

        expect(batches, [
          null,
          DriveSaveBatch(saved: {_album: savedAlbum, photo: savedPhoto}),
        ]);
      });

      test('is still told when the sign-in of a new file is closed, and the '
          'new file is dropped', () async {
        onObtain = () async => throw const DriveSignInCancelled();
        await saveAll([photo, _album])();
        await pumpEventQueue();

        expect(batches, [
          null,
          DriveSaveBatch(saved: {photo: savedPhoto}),
        ]);
        expect(stateOf(_album), isNull);
      });

      test('is forgotten on an account change and sent again', () async {
        switchTo(_bob);
        await pumpEventQueue();
        switchTo(_alice);
        uploads.onUpload = () async => const DriveSaved(savedPhoto);
        await controller().save(photo);

        expect(uploads.uploads, hasLength(3));
      });

      test('is told nothing when the account changes before the batch is '
          'told', () async {
        unawaited(controller().save(photo));
        switchTo(_bob);
        await pumpEventQueue();

        expect(batches.whereType<DriveSaveBatch>(), isEmpty);
      });
    });

    test('logs each finished file with its outcome and time only', () async {
      Logs().outputEvents.clear();
      answerUploadsWith([
        () async => const DriveSaved(savedPhoto),
        () async => const DriveNotSaved(DriveSaveFailure.driveFull),
      ]);

      await saveAll([photo, report])();

      final saves = [
        for (final event in Logs().outputEvents)
          if (event.title.startsWith('DriveSaveController::save:')) event,
      ];
      expect(saves.map((event) => event.title), [
        matches(RegExp(r'^DriveSaveController::save: saved after \d+ ms$')),
        matches(
          RegExp(
            r'^DriveSaveController::save: not saved, driveFull after \d+ ms$',
          ),
        ),
      ]);
      expect(saves.map((event) => event.level), everyElement(Level.info));
      expect(
        Logs().outputEvents.map((event) => '${event.title} ${event.exception}'),
        everyElement(
          isNot(
            anyOf(
              contains(photo.eventId),
              contains(report.eventId),
              contains(photo.roomId),
              contains(savedPhoto.name),
            ),
          ),
        ),
      );
    });
  });

  group('an account change', () {
    test('cancels a fetch nobody watches, releases its file and drops its '
        'result', () async {
      final fetch = Completer<DriveAttachmentFile>();
      attachments.onFetch = () => fetch.future;
      final saving = controller().save(photo);
      await pumpEventQueue();

      switchTo(_bob);
      await pumpEventQueue();
      expect(attachments.cancellation!.isCancelled, isTrue);

      fetch.complete(photoFile);
      await saving;
      expect(attachments.released, [photoFile]);
      expect(uploads.uploads, isEmpty);
      expect(stateOf(photo), isNull);
    });

    for (final (user, change) in [(null, 'logout'), (_bob, 'switch')]) {
      test('a $change drops a save at every step', () async {
        final steps = <void Function()>[
          () =>
              attachments.onFetch = () =>
                  Completer<DriveAttachmentFile>().future,
          () => onObtain = () => Completer<DriveSession>().future,
          () => intents.onCreate = () => Completer<DriveIntent>().future,
          () => uploads.onUpload = () => Completer<DriveSaveOutcome>().future,
        ];
        for (final hold in steps.reversed) {
          switchTo(_alice);
          hold();
          unawaited(controller().save(photo));
          await pumpEventQueue();
          expect(stateOf(photo), const DriveSaveState.saving());

          switchTo(user);
          await pumpEventQueue();
          expect(attachments.cancellation!.isCancelled, isTrue);
          expect(container.read(driveSaveControllerProvider), isEmpty);
        }
      });
    }

    test('cancels a run whose chat was left', () async {
      uploads.onUpload = () => Completer<DriveSaveOutcome>().future;
      final chat = container.listen(driveSaveControllerProvider, (_, _) {});
      unawaited(controller().save(photo));
      await pumpEventQueue();
      chat.close();
      await pumpEventQueue();

      switchTo(_bob);
      await pumpEventQueue();

      expect(uploads.cancellation!.isCancelled, isTrue);
    });

    test('cancels an upload and drops its result, also once the first '
        'account is back', () async {
      final upload = Completer<DriveSaveOutcome>();
      uploads.onUpload = () => upload.future;
      final saving = controller().save(photo);
      await pumpEventQueue();

      switchTo(_bob);
      await pumpEventQueue();
      switchTo(_alice);
      await pumpEventQueue();
      expect(uploads.cancellation!.isCancelled, isTrue);

      upload.complete(const DriveSaved(savedPhoto));
      await saving;
      expect(stateOf(photo), isNull);
      expect(attachments.released, [photoFile]);
    });

    test(
      'a late result does not replace the save of the new account',
      () async {
        final late = Completer<DriveSaveOutcome>();
        uploads.onUpload = () => late.future;
        final first = controller().save(photo);
        await pumpEventQueue();
        switchTo(_bob);
        await pumpEventQueue();

        final current = Completer<DriveSaveOutcome>();
        uploads.onUpload = () => current.future;
        final second = controller().save(photo);
        await pumpEventQueue();
        late.complete(const DriveNotSaved(DriveSaveFailure.rejected));
        await first;
        expect(stateOf(photo), const DriveSaveState.saving());
        await controller().save(photo);
        expect(uploads.uploads, hasLength(2));

        current.complete(const DriveSaved(savedPhoto));
        await second;
        expect(stateOf(photo), const DriveSaveState.saved(savedPhoto));
      },
    );

    test('forgets what the previous account saved', () async {
      await controller().save(photo);
      switchTo(_bob);
      expect(container.read(driveSaveControllerProvider), isEmpty);
    });

    test('disposing the container cancels the runs', () async {
      final upload = Completer<DriveSaveOutcome>();
      uploads.onUpload = () => upload.future;
      final saving = controller().save(photo);
      await pumpEventQueue();

      container.dispose();
      expect(uploads.cancellation!.isCancelled, isTrue);
      attachments.onRelease = () async => throw const FormatException();
      upload.complete(const DriveSaved(savedPhoto));
      await saving;
      expect(attachments.released, [photoFile]);
      expect(reports, hasLength(1));
    });
  });

  group('right after an account change, before the providers refresh,', () {
    for (final (user, change) in [(null, 'logout'), (_bob, 'switch')]) {
      test('a $change drops the result', () async {
        await savePhotoWhile(() => switchTo(user));

        expect(container.read(driveSaveControllerProvider), isEmpty);
      });

      test('a $change asks no session for the account that was left', () async {
        final fetch = Completer<DriveAttachmentFile>();
        attachments.onFetch = () => fetch.future;
        final saving = controller().save(photo);
        await pumpEventQueue();

        switchTo(user);
        fetch.complete(photoFile);
        await saving;

        expect(obtains, 0);
        expect(attachments.released, [photoFile]);
      });

      test('a $change renews no refused token', () async {
        uploads.onUpload = () => Completer<DriveSaveOutcome>().future;
        unawaited(controller().save(photo));
        await pumpEventQueue();

        switchTo(user);

        await expectLater(
          intents.renewSession!(),
          throwsA(
            anyOf(isA<DriveSessionSuperseded>(), isA<DriveRunCancelled>()),
          ),
        );
        expect(renewals, 0);
      });
    }

    test('a switch starts no other file and tells no batch', () async {
      final batches = <DriveSaveBatch?>[];
      container.listen(
        driveSaveBatchProvider,
        (_, batch) => batches.add(batch),
      );
      final upload = Completer<DriveSaveOutcome>();
      uploads.onUpload = () async {
        uploads.onUpload = () => upload.future;
        return const DriveSaved(savedPhoto);
      };
      unawaited(controller().save(photo));
      final savingReport = controller().save(report);
      unawaited(controller().save(_album));
      await pumpEventQueue();

      switchTo(_bob);
      upload.complete(const DriveSaved(savedPhoto));
      await savingReport;
      await pumpEventQueue();

      expect(attachments.fetched, [photo, report]);
      expect(batches.whereType<DriveSaveBatch>(), isEmpty);
    });

    test('a switch away and back keeps the run of that account', () async {
      await savePhotoWhile(() {
        switchTo(_bob);
        switchTo(_alice);
      });

      expect(stateOf(photo), const DriveSaveState.saved(savedPhoto));
      expect(uploads.uploads, hasLength(1));
    });

    test('a save of the new account runs to its end', () async {
      final held = controller();
      uploads.onUpload = () => Completer<DriveSaveOutcome>().future;
      unawaited(held.save(photo));
      await pumpEventQueue();

      switchTo(_bob);
      uploads.onUpload = () async => const DriveSaved(savedPhoto);
      await held.save(photo);

      expect(stateOf(photo), const DriveSaveState.saved(savedPhoto));
      expect(uploads.uploads, hasLength(2));
    });
  });

  group('save in each state:', () {
    const saving = DriveSaveState.saving();
    const saved = DriveSaveState.saved(savedPhoto);

    Future<void> saveWith(DriveSaveOutcome outcome) {
      uploads.onUpload = () async => outcome;
      return controller().save(photo);
    }

    final reach = <DriveSaveState?, Future<void> Function()>{
      null: () async {},
      saving: () async {
        uploads.onUpload = () => Completer<DriveSaveOutcome>().future;
        unawaited(controller().save(photo));
      },
      saved: () => saveWith(const DriveSaved(savedPhoto)),
      const DriveSaveState.notSaved(DriveSaveFailure.rejected): () =>
          saveWith(const DriveNotSaved(DriveSaveFailure.rejected)),
      const DriveSaveState.unconfirmed(): () =>
          saveWith(const DriveSaveUnknown()),
    };
    final sendable = {
      null,
      const DriveSaveState.notSaved(DriveSaveFailure.rejected),
      const DriveSaveState.unconfirmed(),
    };

    for (final MapEntry(key: from, value: arrange) in reach.entries) {
      test('save from $from', () async {
        await arrange();
        await pumpEventQueue();
        expect(stateOf(photo), from);
        unawaited(controller().save(photo));
        expect(stateOf(photo), sendable.contains(from) ? saving : from);
      });
    }
  });
}
