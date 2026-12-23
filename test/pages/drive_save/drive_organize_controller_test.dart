import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart' show Level, Logs;
import 'package:twake_chat/domain/drive/exceptions/drive_exception.dart';
import 'package:twake_chat/domain/drive/exceptions/drive_folder_picker_failed.dart';
import 'package:twake_chat/domain/drive/entities/drive_intent.dart';
import 'package:twake_chat/domain/drive/entities/drive_move_request.dart';
import 'package:twake_chat/domain/drive/entities/drive_organize_outcome.dart';
import 'package:twake_chat/domain/drive/entities/drive_save_outcome.dart';
import 'package:twake_chat/domain/drive/sources/drive_file_intent_source.dart';
import 'package:twake_chat/pages/drive_save/drive_save_controller.dart';
import 'package:twake_chat/pages/drive_save/drive_organize_controller.dart';
import 'package:twake_chat/pages/drive_save/providers/drive_save_batch.provider.dart';
import 'package:twake_chat/pages/drive_save/states/drive_organize_state.dart';
import 'package:twake_chat/pages/drive_save/states/drive_save_batch.dart';
import 'package:twake_chat/pages/drive_save/states/drive_save_state.dart';

import '../../domain/drive/support/fake_drive_save.dart';
import '../../providers/fake_active_user_id.dart';
import 'support/drive_save_harness.dart';

const _bob = '@bob:example.org';
const _savedReport = DriveSavedFile(fileId: 'file-2', name: 'report.pdf');
const _files = [savedPhoto, _savedReport];
const _moved = DriveOrganizedFile(name: 'photo (1).png', path: '/Work/a.png');

void main() {
  late DriveSaveHarness drive;

  setUp(() => drive = DriveSaveHarness());

  DriveOrganizeController organizer() =>
      drive.container.read(driveOrganizeControllerProvider.notifier);
  DriveOrganizeState state() =>
      drive.container.read(driveOrganizeControllerProvider);
  DriveMoveRequest request() =>
      (state() as DriveOrganizeChoosingFolder).request;
  void switchTo(String? userId) =>
      drive.container.read(fakeActiveUserIdProvider.notifier).switchTo(userId);

  Future<void> organizing() async {
    unawaited(organizer().organize(_files));
    await pumpEventQueue();
  }

  Future<void> answerWith(DriveOrganizeOutcome outcome) async {
    await organizing();
    organizer().completeOrganize(request(), outcome);
    await pumpEventQueue();
  }

  test(
    'asks one folder for all the files and tells what Drive moved',
    () async {
      final done = organizer().organize(_files);
      expect(state(), const DriveOrganizeState.openingFolders(_files));
      await pumpEventQueue();

      expect(request().fileIds, ['file-1', 'file-2']);
      organizer().completeOrganize(
        request(),
        const DriveOrganized(_moved, count: 2),
      );
      await done;

      expect(state(), const DriveOrganizeState.organized(_moved, count: 2));
      expect(drive.intents.actions, [DriveFileIntentAction.move]);
    },
  );

  test('Drive naming fewer files than sent is a move that replaced files of '
      'the same name', () async {
    await answerWith(const DriveOrganized(_moved, count: 1));

    expect(
      state(),
      const DriveOrganizeState.organizedWithReplacement(
        _moved,
        count: 1,
        total: 2,
      ),
    );
  });

  test('no file to organize opens nothing', () async {
    await organizer().organize(const []);
    expect(state(), const DriveOrganizeState.idle());
    expect(drive.intents.actions, isEmpty);
  });

  test(
    'a cancel keeps the files where they are and frees the picker',
    () async {
      await answerWith(const DriveOrganizeCancelled());
      expect(state(), const DriveOrganizeState.idle());

      await organizing();
      expect(state(), isA<DriveOrganizeChoosingFolder>());
    },
  );

  test('a failure keeps the files, and a retry asks again for the same '
      'files', () async {
    await answerWith(const DriveOrganizeFailed(DriveFolderPickerFailed()));
    expect(state(), const DriveOrganizeState.notOrganized(_files));

    await organizing();
    expect(request().fileIds, ['file-1', 'file-2']);
    expect(drive.intents.actions, hasLength(2));
  });

  test('a move Drive cannot confirm is unconfirmed, not a failure to '
      'retry', () async {
    await answerWith(const DriveOrganizeUnknown());

    expect(state(), const DriveOrganizeState.unconfirmed(count: 2));
    expect(drive.intents.actions, hasLength(1));
  });

  test('an error is thrown, and still keeps the files and frees the picker '
      'for a retry', () async {
    drive.intents.onCreate = () async => throw StateError('broken');
    await expectLater(organizer().organize(_files), throwsStateError);
    expect(state(), const DriveOrganizeState.notOrganized(_files));

    drive.intents.onCreate = () async => driveIntent('intent-retry');
    await organizing();
    expect(state(), isA<DriveOrganizeChoosingFolder>());
  });

  for (final (ending, answer, last)
      in <(String, DriveOrganizeOutcome, DriveOrganizeState)>[
        (
          'a move',
          const DriveOrganized(_moved, count: 2),
          const DriveOrganizeState.organized(_moved, count: 2),
        ),
        (
          'a move that replaced files',
          const DriveOrganized(_moved, count: 1),
          const DriveOrganizeState.organizedWithReplacement(
            _moved,
            count: 1,
            total: 2,
          ),
        ),
        (
          'a failure',
          const DriveOrganizeFailed(DriveFolderPickerFailed()),
          const DriveOrganizeState.notOrganized(_files),
        ),
        (
          'an unknown move',
          const DriveOrganizeUnknown(),
          const DriveOrganizeState.unconfirmed(count: 2),
        ),
        (
          'a cancel',
          const DriveOrganizeCancelled(),
          const DriveOrganizeState.idle(),
        ),
      ]) {
    test('$ending goes from opening to choosing to one result, and frees '
        'the picker for the next organize', () async {
      final states = <DriveOrganizeState>[];
      drive.container.listen(
        driveOrganizeControllerProvider,
        (_, next) => states.add(next),
      );
      await organizing();
      final asked = request();
      organizer().completeOrganize(asked, answer);
      await pumpEventQueue();

      expect(states, [
        const DriveOrganizeState.openingFolders(_files),
        DriveOrganizeState.choosingFolder(asked),
        last,
      ]);
      await organizing();
      expect(request(), isNot(asked));
    });
  }

  test('a provider disposed while the picker is open ends the organize '
      'quietly', () async {
    final done = organizer().organize(_files);
    await pumpEventQueue();
    expect(state(), isA<DriveOrganizeChoosingFolder>());

    drive.container.dispose();

    await expectLater(done, completes);
  });

  test('an intent Drive refuses is not organized and its cause is '
      'logged', () async {
    Logs().outputEvents.clear();
    drive.intents.onCreate = () async => throw const DriveIntentFailed();

    await organizer().organize(_files);

    expect(state(), const DriveOrganizeState.notOrganized(_files));
    expect(
      Logs().outputEvents.where(
        (event) =>
            event.title == 'DriveOrganizeController::organize' &&
            event.level == Level.warning &&
            event.exception is DriveIntentFailed,
      ),
      hasLength(1),
    );
  });

  test('a second organize while one runs opens no second picker', () async {
    await organizing();
    final first = request();
    await organizing();

    expect(request(), first);
    expect(drive.intents.actions, hasLength(1));
  });

  test('only the first answer counts, and only for its request', () async {
    await organizing();
    final asked = request();
    organizer()
      ..completeOrganize(
        asked.copyWith(intent: driveIntent('other')),
        const DriveOrganizeFailed(DriveFolderPickerFailed()),
      )
      ..completeOrganize(asked, const DriveOrganized(_moved, count: 2))
      ..completeOrganize(
        asked,
        const DriveOrganizeFailed(DriveFolderPickerFailed()),
      );
    await pumpEventQueue();
    expect(state(), const DriveOrganizeState.organized(_moved, count: 2));
  });

  test('a save queue keeps working while the picker is open', () async {
    final batches = <DriveSaveBatch?>[];
    drive.container.listen(
      driveSaveBatchProvider,
      (_, batch) => batches.add(batch),
    );
    await organizing();

    await drive.controller.save(report);
    await pumpEventQueue();

    expect(
      drive.container.read(driveSaveControllerProvider)[report],
      const DriveSaveState.saved(savedPhoto),
    );
    expect(batches.last, DriveSaveBatch(saved: {report: savedPhoto}));
    expect(state(), isA<DriveOrganizeChoosingFolder>());
  });

  test('a file saved again after a move is organized as the file stored '
      'last', () async {
    Future<List<DriveSavedFile>> savedOnTap() async {
      await drive.controller.save(photo);
      await pumpEventQueue();
      return drive.container
          .read(driveSaveBatchProvider)!
          .saved
          .values
          .toList();
    }

    unawaited(organizer().organize(await savedOnTap()));
    await pumpEventQueue();
    organizer().completeOrganize(
      request(),
      const DriveOrganized(_moved, count: 1),
    );
    await pumpEventQueue();
    expect(drive.intents.actions.last, DriveFileIntentAction.move);

    drive.uploads.onUpload = () async => const DriveSaved(
      DriveSavedFile(fileId: 'file-9', name: 'photo (2).png'),
    );
    unawaited(organizer().organize(await savedOnTap()));
    await pumpEventQueue();

    expect(request().fileIds, ['file-9']);
    expect(drive.uploads.uploads, hasLength(2));
    expect(drive.intents.actions, [
      DriveFileIntentAction.upload,
      DriveFileIntentAction.move,
      DriveFileIntentAction.upload,
      DriveFileIntentAction.move,
    ]);
  });

  for (final (user, change) in [(null, 'logout'), (_bob, 'switch')]) {
    for (final (moment, refreshed) in [
      ('while the picker is prepared opens none', true),
      ('before the providers refresh opens no picker', false),
    ]) {
      test('a $change $moment', () async {
        final states = <DriveOrganizeState>[];
        drive.container.listen(
          driveOrganizeControllerProvider,
          (_, next) => states.add(next),
        );
        final intent = Completer<DriveIntent>();
        drive.intents.onCreate = () => intent.future;
        final done = organizer().organize(_files);
        await pumpEventQueue();

        switchTo(user);
        if (refreshed) await pumpEventQueue();
        intent.complete(driveIntent('late'));
        await done;

        expect(state(), const DriveOrganizeState.idle());
        expect(states, isNot(contains(isA<DriveOrganizeChoosingFolder>())));
      });
    }

    test('a $change drops the open picker and its late answer', () async {
      await organizing();
      final asked = request();

      switchTo(user);
      await pumpEventQueue();
      expect(state(), const DriveOrganizeState.idle());
      organizer().completeOrganize(
        asked,
        const DriveOrganized(_moved, count: 2),
      );
      await pumpEventQueue();
      expect(state(), const DriveOrganizeState.idle());

      await organizing();
      expect(state(), isA<DriveOrganizeChoosingFolder>());
    });
  }
}
