import 'dart:async';
import 'dart:collection';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/domain/drive/entities/drive_attachment_ref.dart';
import 'package:twake_chat/domain/drive/entities/drive_save_outcome.dart';
import 'package:twake_chat/domain/drive/exceptions/drive_exception.dart';
import 'package:twake_chat/domain/drive/exceptions/drive_save_exception.dart';
import 'package:twake_chat/pages/drive_save/widgets/drive_save_notices.dart';
import 'package:twake_chat/widgets/twake_components/twake_toast/twake_toast.dart';
import 'package:twake_chat/widgets/twake_components/twake_toast/twake_toast_style.dart';

import '../../../domain/drive/support/fake_drive_save.dart';
import '../support/drive_save_harness.dart';

const _unconfirmed = "Couldn't confirm the save. Check Twake Drive.";
const _album = DriveAttachmentRef(roomId: '!room:example.org', eventId: r'$3');

final _toast = find.byType(TwakeToast);
final _organize = find.text('Organize');

TwakeToast _shownToast(WidgetTester tester) => tester.widget(_toast);

void _toastTest(
  String name,
  Future<void> Function(WidgetTester tester, DriveSaveHarness drive) body,
) => testWidgets(name, (tester) => body(tester, DriveSaveHarness()));

extension on DriveSaveHarness {
  void answerInTurn(List<DriveSaveOutcome> outcomes) {
    final answers = Queue.of(outcomes);
    uploads.onUpload = () async => answers.removeFirst();
  }

  Future<void> saveOn(
    WidgetTester tester, [
    Iterable<DriveAttachmentRef> attachments = const [photo],
  ]) async {
    await pump(tester, const SizedBox());
    await Future.wait(attachments.map(controller.save));
    await tester.pumpAndSettle();
  }

  Future<void> saveAgain(WidgetTester tester, DriveAttachmentRef ref) async {
    await controller.save(ref);
    await tester.pumpAndSettle();
  }

  Future<Completer<DriveSaveOutcome>> startSaving(
    WidgetTester tester,
    Widget screen,
  ) async {
    final upload = Completer<DriveSaveOutcome>();
    uploads.onUpload = () => upload.future;
    await pump(tester, screen);
    unawaited(controller.save(photo));
    await tester.pump();
    return upload;
  }
}

Future<void> _expectGoneAfter(WidgetTester tester, Duration shown) async {
  await tester.pump(shown - const Duration(seconds: 1));
  expect(_toast, findsOneWidget);

  await tester.pump(const Duration(seconds: 1));
  await tester.pumpAndSettle();
  expect(_toast, findsNothing);
}

Future<void> _expectOnly(
  WidgetTester tester,
  String message, {
  required TwakeToastKind kind,
  required bool organizes,
}) async {
  expect(find.text(message), findsOneWidget);
  expect(_toast, findsOneWidget);
  expect(_shownToast(tester).kind, kind);
  expect(_organize, organizes ? findsOneWidget : findsNothing);
  await _expectGoneAfter(
    tester,
    organizes
        ? DriveSaveNotices.savedToastDuration
        : TwakeToastStyle.autoCloseDuration,
  );
}

Future<void> _expectOnlyError(WidgetTester tester, String message) =>
    _expectOnly(tester, message, kind: TwakeToastKind.error, organizes: false);

Future<void> _expectGoneOnTime(WidgetTester tester) =>
    _expectGoneAfter(tester, DriveSaveNotices.savedToastDuration);

void _savedFileTests() {
  _toastTest('saved is told with Organize and a close button', (
    tester,
    drive,
  ) async {
    await drive.saveOn(tester);

    expect(find.text('Saved to Drive'), findsOneWidget);
    expect(_shownToast(tester).kind, TwakeToastKind.success);
    expect(_organize, findsOneWidget);
    expect(find.byKey(TwakeToast.closeKey), findsOneWidget);
  });

  _toastTest('saved again later is sent again and told again with '
      'Organize', (tester, drive) async {
    await drive.saveOn(tester);
    await tester.pump(DriveSaveNotices.savedToastDuration);
    await tester.pumpAndSettle();
    expect(_toast, findsNothing);

    await drive.saveAgain(tester, photo);

    expect(find.text('Saved to Drive'), findsOneWidget);
    expect(_organize, findsOneWidget);
    expect(drive.uploads.uploads, hasLength(2));
  });

  _toastTest('saved is gone after 8 s', (tester, drive) async {
    await drive.saveOn(tester);
    await _expectGoneOnTime(tester);
  });

  _toastTest('the close button takes the toast away', (tester, drive) async {
    await drive.saveOn(tester);
    await tester.tap(find.byKey(TwakeToast.closeKey));
    await tester.pumpAndSettle();
    expect(_toast, findsNothing);
  });
}

void _failedFileTests() {
  _toastTest('a file that cannot be fetched is told', (tester, drive) async {
    drive.attachments.onFetch = () async =>
        throw const DriveAttachmentUnavailable();
    await drive.saveOn(tester);
    await _expectOnlyError(tester, "Couldn't get the file");
  });

  _toastTest('an intent that cannot be created is told', (tester, drive) async {
    drive.intents.onCreate = () async => throw const DriveIntentFailed();
    await drive.saveOn(tester);
    await _expectOnlyError(tester, "Couldn't reach Twake Drive");
  });

  _toastTest('a Drive without the service is told', (tester, drive) async {
    drive.intents.onCreate = () async => throw const DriveServiceMissing();
    await drive.saveOn(tester);
    await _expectOnlyError(tester, "Save to Drive isn't available");
  });

  for (final (failure, message) in [
    (DriveSaveFailure.tooLarge, 'The file is too large for Twake Drive'),
    (DriveSaveFailure.driveUnreachable, "Couldn't reach Twake Drive"),
    (DriveSaveFailure.driveFull, 'Your Twake Drive is full'),
    (DriveSaveFailure.rejected, "Couldn't save to Twake Drive"),
  ]) {
    _toastTest('${failure.name} of the upload is told', (tester, drive) async {
      drive.uploads.onUpload = () async => DriveNotSaved(failure);
      await drive.saveOn(tester);
      await _expectOnlyError(tester, message);
    });
  }
}

void _untoldAndUnknownFileTests() {
  _toastTest('an unknown outcome is told as unknown', (tester, drive) async {
    drive.uploads.onUpload = () async => const DriveSaveUnknown();
    await drive.saveOn(tester);
    await _expectOnlyError(tester, _unconfirmed);
  });

  _toastTest('a sign-in the user closed is not told', (tester, drive) async {
    drive.intents.onCreate = () async => throw const DriveSignInCancelled();
    await drive.saveOn(tester);
    expect(_toast, findsNothing);
  });
}

void _countedFilesTests() {
  _toastTest('saved are counted', (tester, drive) async {
    await drive.saveOn(tester, [photo, report]);
    await _expectOnly(
      tester,
      '2 files saved to Drive',
      kind: TwakeToastKind.success,
      organizes: true,
    );
  });

  for (final (failure, reason) in [
    (DriveSaveFailure.driveFull, 'Your Twake Drive is full'),
    (DriveSaveFailure.tooLarge, 'The files are too large for Twake Drive'),
  ]) {
    _toastTest('failed as ${failure.name} are counted with that reason, in '
        'the plural', (tester, drive) async {
      drive.uploads.onUpload = () async => DriveNotSaved(failure);
      await drive.saveOn(tester, [photo, report]);
      await _expectOnlyError(
        tester,
        "2 files couldn't be saved to Drive\n$reason",
      );
    });
  }

  _toastTest('failed for several reasons are only counted', (
    tester,
    drive,
  ) async {
    drive.answerInTurn(const [
      DriveNotSaved(DriveSaveFailure.driveFull),
      DriveNotSaved(DriveSaveFailure.rejected),
    ]);
    await drive.saveOn(tester, [photo, report]);
    await _expectOnlyError(tester, "2 files couldn't be saved to Drive");
  });

  _toastTest('unconfirmed are counted', (tester, drive) async {
    drive.uploads.onUpload = () async => const DriveSaveUnknown();
    await drive.saveOn(tester, [photo, report]);
    await _expectOnlyError(
      tester,
      "Couldn't confirm 2 saves. Check Twake Drive.",
    );
  });
}

void _mixedResultsTests() {
  for (final (name, outcomes, message, organizes) in [
    (
      'with mixed results are told in one toast, a line per group, with '
          'Organize for the saved ones',
      const [
        DriveSaved(savedPhoto),
        DriveNotSaved(DriveSaveFailure.driveFull),
        DriveSaveUnknown(),
      ],
      'Saved to Drive\nYour Twake Drive is full\n$_unconfirmed',
      true,
    ),
    (
      'failed and unconfirmed offer no Organize',
      const [DriveNotSaved(DriveSaveFailure.rejected), DriveSaveUnknown()],
      "Couldn't save to Twake Drive\n$_unconfirmed",
      false,
    ),
  ]) {
    _toastTest(name, (tester, drive) async {
      drive.answerInTurn(outcomes);
      await drive.saveOn(tester, [photo, report, _album].take(outcomes.length));
      await _expectOnly(
        tester,
        message,
        kind: TwakeToastKind.error,
        organizes: organizes,
      );
    });
  }

  _toastTest('with Organize and a failure are gone after 8 s', (
    tester,
    drive,
  ) async {
    drive.answerInTurn(const [
      DriveSaved(savedPhoto),
      DriveNotSaved(DriveSaveFailure.driveFull),
    ]);
    await drive.saveOn(tester, [photo, report]);
    expect(_organize, findsOneWidget);
    await _expectGoneOnTime(tester);
  });
}

void _oneToastTests() {
  _toastTest('a queue is told once, when it drains, and no file is told on '
      'its own', (tester, drive) async {
    final answers = [
      Completer<DriveSaveOutcome>(),
      Completer<DriveSaveOutcome>(),
    ];
    final pending = Queue.of(answers);
    drive.uploads.onUpload = () => pending.removeFirst().future;
    await drive.pump(tester, const SizedBox());
    final saving = Future.wait([photo, report].map(drive.controller.save));

    answers.first.complete(const DriveSaved(savedPhoto));
    await tester.pumpAndSettle();
    expect(_toast, findsNothing);

    answers.last.complete(const DriveNotSaved(DriveSaveFailure.rejected));
    await saving;
    await tester.pumpAndSettle();

    await _expectOnly(
      tester,
      "Saved to Drive\nCouldn't save to Twake Drive",
      kind: TwakeToastKind.error,
      organizes: true,
    );
  });

  _toastTest('a new toast takes the place of the previous one', (
    tester,
    drive,
  ) async {
    await drive.saveOn(tester);
    drive.uploads.onUpload = () async =>
        const DriveNotSaved(DriveSaveFailure.rejected);
    await drive.saveAgain(tester, report);

    await _expectOnlyError(tester, "Couldn't save to Twake Drive");
  });

  _toastTest('the same result twice is told twice', (tester, drive) async {
    drive.uploads.onUpload = () async =>
        const DriveNotSaved(DriveSaveFailure.rejected);
    await drive.saveOn(tester);
    await _expectOnlyError(tester, "Couldn't save to Twake Drive");
    expect(_toast, findsNothing);

    await drive.saveAgain(tester, photo);

    await _expectOnlyError(tester, "Couldn't save to Twake Drive");
  });
}

void _screenAndAccountTests() {
  _toastTest('a result after the chat closed is told on the next screen', (
    tester,
    drive,
  ) async {
    final upload = await drive.startSaving(tester, const Text('chat'));
    await drive.pump(tester, const Text('chat list'));

    upload.complete(const DriveSaveUnknown());
    await tester.pumpAndSettle();

    expect(find.text('chat list'), findsOneWidget);
    await _expectOnlyError(tester, _unconfirmed);
  });

  _toastTest('a result of the account that was left is not told', (
    tester,
    drive,
  ) async {
    final upload = await drive.startSaving(tester, const SizedBox());

    drive.switchAccount();
    await tester.pump();
    upload.complete(const DriveNotSaved(DriveSaveFailure.rejected));
    await tester.pumpAndSettle();

    expect(_toast, findsNothing);
    expect(drive.uploads.cancellation?.isCancelled, isTrue);
  });

  _toastTest('an account switch takes the saved toast and its Organize '
      'away', (tester, drive) async {
    await drive.saveOn(tester);
    expect(_organize, findsOneWidget);

    drive.switchAccount();
    await tester.pumpAndSettle();

    expect(_toast, findsNothing);
  });
}

void main() {
  group('one file', () {
    _savedFileTests();
    _failedFileTests();
    _untoldAndUnknownFileTests();
  });
  group('several files', () {
    _countedFilesTests();
    _mixedResultsTests();
  });
  _oneToastTests();
  _screenAndAccountTests();
}
