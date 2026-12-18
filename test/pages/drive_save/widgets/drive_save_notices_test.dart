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

void main() {
  late DriveSaveHarness drive;

  final toast = find.byType(TwakeToast);

  setUp(() => drive = DriveSaveHarness());

  TwakeToast shownToast(WidgetTester tester) => tester.widget(toast);

  void answerInTurn(List<DriveSaveOutcome> outcomes) {
    final answers = Queue.of(outcomes);
    drive.uploads.onUpload = () async => answers.removeFirst();
  }

  Future<void> saveOn(
    WidgetTester tester, [
    Iterable<DriveAttachmentRef> attachments = const [photo],
  ]) async {
    await drive.pump(tester, const SizedBox());
    await Future.wait(attachments.map(drive.controller.save));
    await tester.pumpAndSettle();
  }

  Future<void> expectGoneAfter(WidgetTester tester, Duration shown) async {
    await tester.pump(shown - const Duration(seconds: 1));
    expect(toast, findsOneWidget);

    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(toast, findsNothing);
  }

  Future<void> expectOnly(
    WidgetTester tester,
    String message, {
    required TwakeToastKind kind,
    required Duration shownFor,
  }) async {
    expect(find.text(message), findsOneWidget);
    expect(toast, findsOneWidget);
    expect(shownToast(tester).kind, kind);
    await expectGoneAfter(tester, shownFor);
  }

  Future<void> expectOnlyError(WidgetTester tester, String message) =>
      expectOnly(
        tester,
        message,
        kind: TwakeToastKind.error,
        shownFor: TwakeToastStyle.autoCloseDuration,
      );

  Future<void> expectGoneOnTime(WidgetTester tester) =>
      expectGoneAfter(tester, DriveSaveNotices.savedToastDuration);

  Future<void> saveAgain(WidgetTester tester, DriveAttachmentRef ref) async {
    await drive.controller.save(ref);
    await tester.pumpAndSettle();
  }

  Future<Completer<DriveSaveOutcome>> startSaving(
    WidgetTester tester,
    Widget screen,
  ) async {
    final upload = Completer<DriveSaveOutcome>();
    drive.uploads.onUpload = () => upload.future;
    await drive.pump(tester, screen);
    unawaited(drive.controller.save(photo));
    await tester.pump();
    return upload;
  }

  group('one file', () {
    testWidgets('saved is told with a close button', (tester) async {
      await saveOn(tester);

      expect(find.text('Saved to Drive'), findsOneWidget);
      expect(shownToast(tester).kind, TwakeToastKind.success);
      expect(find.byKey(TwakeToast.closeKey), findsOneWidget);
    });

    testWidgets('saved again is told again and not sent again', (tester) async {
      await saveOn(tester);
      await tester.pump(DriveSaveNotices.savedToastDuration);
      await tester.pumpAndSettle();
      expect(toast, findsNothing);

      await saveAgain(tester, photo);

      expect(find.text('Saved to Drive'), findsOneWidget);
      expect(drive.uploads.uploads, hasLength(1));
    });

    testWidgets('saved is gone after 8 s', (tester) async {
      await saveOn(tester);
      await expectGoneOnTime(tester);
    });

    testWidgets('the close button takes the toast away', (tester) async {
      await saveOn(tester);
      await tester.tap(find.byKey(TwakeToast.closeKey));
      await tester.pumpAndSettle();
      expect(toast, findsNothing);
    });

    testWidgets('a file that cannot be fetched is told', (tester) async {
      drive.attachments.onFetch = () async =>
          throw const DriveAttachmentUnavailable();
      await saveOn(tester);
      await expectOnlyError(tester, "Couldn't get the file");
    });

    testWidgets('an intent that cannot be created is told', (tester) async {
      drive.intents.onCreate = () async => throw const DriveIntentFailed();
      await saveOn(tester);
      await expectOnlyError(tester, "Couldn't reach Twake Drive");
    });

    testWidgets('a Drive without the service is told', (tester) async {
      drive.intents.onCreate = () async => throw const DriveServiceMissing();
      await saveOn(tester);
      await expectOnlyError(tester, "Save to Drive isn't available");
    });

    for (final (failure, message) in [
      (DriveSaveFailure.tooLarge, 'The file is too large for Twake Drive'),
      (DriveSaveFailure.driveUnreachable, "Couldn't reach Twake Drive"),
      (DriveSaveFailure.driveFull, 'Your Twake Drive is full'),
      (DriveSaveFailure.rejected, "Couldn't save to Twake Drive"),
    ]) {
      testWidgets('${failure.name} of the upload is told', (tester) async {
        drive.uploads.onUpload = () async => DriveNotSaved(failure);
        await saveOn(tester);
        await expectOnlyError(tester, message);
      });
    }

    testWidgets('an unknown outcome is told as unknown', (tester) async {
      drive.uploads.onUpload = () async => const DriveSaveUnknown();
      await saveOn(tester);
      await expectOnlyError(tester, _unconfirmed);
    });

    testWidgets('a sign-in the user closed is not told', (tester) async {
      drive.intents.onCreate = () async => throw const DriveSignInCancelled();
      await saveOn(tester);
      expect(toast, findsNothing);
    });
  });

  group('several files', () {
    testWidgets('saved are counted', (tester) async {
      await saveOn(tester, [photo, report]);
      await expectOnly(
        tester,
        '2 files saved to Drive',
        kind: TwakeToastKind.success,
        shownFor: DriveSaveNotices.savedToastDuration,
      );
    });

    for (final (failure, reason) in [
      (DriveSaveFailure.driveFull, 'Your Twake Drive is full'),
      (DriveSaveFailure.tooLarge, 'The files are too large for Twake Drive'),
    ]) {
      testWidgets('failed as ${failure.name} are counted with that reason, in '
          'the plural', (tester) async {
        drive.uploads.onUpload = () async => DriveNotSaved(failure);
        await saveOn(tester, [photo, report]);
        await expectOnlyError(
          tester,
          "2 files couldn't be saved to Drive\n$reason",
        );
      });
    }

    testWidgets('failed for several reasons are only counted', (tester) async {
      answerInTurn(const [
        DriveNotSaved(DriveSaveFailure.driveFull),
        DriveNotSaved(DriveSaveFailure.rejected),
      ]);
      await saveOn(tester, [photo, report]);
      await expectOnlyError(tester, "2 files couldn't be saved to Drive");
    });

    testWidgets('unconfirmed are counted', (tester) async {
      drive.uploads.onUpload = () async => const DriveSaveUnknown();
      await saveOn(tester, [photo, report]);
      await expectOnlyError(
        tester,
        "Couldn't confirm 2 saves. Check Twake Drive.",
      );
    });

    for (final (name, outcomes, message, shownFor) in [
      (
        'with mixed results are told in one toast, a line per group',
        const [
          DriveSaved(savedPhoto),
          DriveNotSaved(DriveSaveFailure.driveFull),
          DriveSaveUnknown(),
        ],
        'Saved to Drive\nYour Twake Drive is full\n$_unconfirmed',
        DriveSaveNotices.savedToastDuration,
      ),
      (
        'failed and unconfirmed are told in one toast',
        const [DriveNotSaved(DriveSaveFailure.rejected), DriveSaveUnknown()],
        "Couldn't save to Twake Drive\n$_unconfirmed",
        TwakeToastStyle.autoCloseDuration,
      ),
    ]) {
      testWidgets(name, (tester) async {
        answerInTurn(outcomes);
        await saveOn(tester, [photo, report, _album].take(outcomes.length));
        await expectOnly(
          tester,
          message,
          kind: TwakeToastKind.error,
          shownFor: shownFor,
        );
      });
    }

    testWidgets('with a saved file and a failure are gone after 8 s', (
      tester,
    ) async {
      answerInTurn(const [
        DriveSaved(savedPhoto),
        DriveNotSaved(DriveSaveFailure.driveFull),
      ]);
      await saveOn(tester, [photo, report]);
      await expectGoneOnTime(tester);
    });
  });

  testWidgets('a queue is told once, when it drains, and no file is told on '
      'its own', (tester) async {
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
    expect(toast, findsNothing);

    answers.last.complete(const DriveNotSaved(DriveSaveFailure.rejected));
    await saving;
    await tester.pumpAndSettle();

    await expectOnly(
      tester,
      "Saved to Drive\nCouldn't save to Twake Drive",
      kind: TwakeToastKind.error,
      shownFor: DriveSaveNotices.savedToastDuration,
    );
  });

  testWidgets('a new toast takes the place of the previous one', (
    tester,
  ) async {
    await saveOn(tester);
    drive.uploads.onUpload = () async =>
        const DriveNotSaved(DriveSaveFailure.rejected);
    await saveAgain(tester, report);

    await expectOnlyError(tester, "Couldn't save to Twake Drive");
  });

  testWidgets('a result after the chat closed is told on the next screen', (
    tester,
  ) async {
    final upload = await startSaving(tester, const Text('chat'));
    await drive.pump(tester, const Text('chat list'));

    upload.complete(const DriveSaveUnknown());
    await tester.pumpAndSettle();

    expect(find.text('chat list'), findsOneWidget);
    await expectOnlyError(tester, _unconfirmed);
  });

  testWidgets('a result of the account that was left is not told', (
    tester,
  ) async {
    final upload = await startSaving(tester, const SizedBox());

    drive.switchAccount();
    await tester.pump();
    upload.complete(const DriveNotSaved(DriveSaveFailure.rejected));
    await tester.pumpAndSettle();

    expect(toast, findsNothing);
    expect(drive.uploads.cancellation?.isCancelled, isTrue);
  });

  testWidgets('an account switch takes the saved toast away', (tester) async {
    await saveOn(tester);

    drive.switchAccount();
    await tester.pumpAndSettle();

    expect(toast, findsNothing);
  });

  testWidgets('the same result twice is told twice', (tester) async {
    drive.uploads.onUpload = () async =>
        const DriveNotSaved(DriveSaveFailure.rejected);
    await saveOn(tester);
    await expectOnlyError(tester, "Couldn't save to Twake Drive");
    expect(toast, findsNothing);

    await saveAgain(tester, photo);

    await expectOnlyError(tester, "Couldn't save to Twake Drive");
  });
}
