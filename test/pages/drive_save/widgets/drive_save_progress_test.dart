import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/domain/drive/entities/drive_attachment_ref.dart';
import 'package:twake_chat/domain/drive/entities/drive_save_outcome.dart';
import 'package:twake_chat/pages/drive_save/widgets/drive_save_progress.dart';
import 'package:twake_chat/widgets/twake_components/twake_loading/twake_progress_indicator.dart';

import '../../../domain/drive/support/fake_drive_save.dart';
import '../support/drive_save_harness.dart';

class _Attachment extends StatefulWidget {
  const _Attachment({super.key, required this.size, required this.onTap});

  final Size size;
  final VoidCallback onTap;

  @override
  State<_Attachment> createState() => _AttachmentState();
}

class _AttachmentState extends State<_Attachment> {
  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: widget.onTap,
    child: SizedBox.fromSize(
      size: widget.size,
      child: const ColoredBox(color: Colors.blue),
    ),
  );
}

void main() {
  late DriveSaveHarness drive;
  late Completer<DriveSaveOutcome> upload;
  late int taps;

  final spinner = find.byKey(DriveSaveSpinner.spinnerKey);
  final attachmentKey = GlobalKey<_AttachmentState>();
  final attachment = find.byKey(attachmentKey);

  setUp(() {
    drive = DriveSaveHarness();
    taps = 0;
  });

  Future<void> show(
    WidgetTester tester, {
    DriveAttachmentRef? of = photo,
    Size size = const Size(200, 120),
  }) {
    upload = Completer();
    drive.uploads.onUpload = () => upload.future;
    return drive.pump(
      tester,
      Center(
        child: DriveSaveProgress(
          attachment: of,
          child: _Attachment(
            key: attachmentKey,
            size: size,
            onTap: () => taps++,
          ),
        ),
      ),
    );
  }

  Future<void> savePhoto(WidgetTester tester) async {
    unawaited(drive.controller.save(photo));
    await tester.pump();
  }

  Future<void> finishSaved(WidgetTester tester) async {
    upload.complete(const DriveSaved(savedPhoto));
    await tester.pumpAndSettle();
  }

  testWidgets('shows nothing over an attachment that is not saving', (
    tester,
  ) async {
    await show(tester);
    expect(spinner, findsNothing);
    expect(attachment, findsOneWidget);
  });

  testWidgets('shows a spinner centred over the attachment while it saves, '
      'and none once it is saved', (tester) async {
    await show(tester);
    await savePhoto(tester);

    expect(spinner, findsOneWidget);
    expect(
      find.descendant(
        of: spinner,
        matching: find.byType(TwakeProgressIndicator),
      ),
      findsOneWidget,
    );
    expect(tester.getCenter(spinner), tester.getCenter(attachment));
    final driveIcon = find.descendant(
      of: spinner,
      matching: find.byKey(DriveSaveSpinner.driveIconKey),
    );
    expect(driveIcon, findsOneWidget);
    expect(tester.getCenter(driveIcon), tester.getCenter(spinner));

    await finishSaved(tester);
    expect(spinner, findsNothing);
  });

  testWidgets('tells a screen reader that the attachment is being saved', (
    tester,
  ) async {
    await show(tester);
    expect(find.bySemanticsLabel('Saving to Twake Drive'), findsNothing);

    await savePhoto(tester);
    expect(find.bySemanticsLabel('Saving to Twake Drive'), findsOneWidget);

    await finishSaved(tester);
    expect(find.bySemanticsLabel('Saving to Twake Drive'), findsNothing);
  });

  testWidgets('shows the spinner while the attachment waits in the queue', (
    tester,
  ) async {
    await show(tester, of: report);
    unawaited(drive.controller.save(photo));
    unawaited(drive.controller.save(report));
    await tester.pump();

    expect(drive.uploads.uploads, hasLength(1));
    expect(spinner, findsOneWidget);
    await finishSaved(tester);
  });

  testWidgets('a failed save takes the spinner away', (tester) async {
    await show(tester);
    await savePhoto(tester);

    upload.complete(const DriveNotSaved(DriveSaveFailure.rejected));
    await tester.pumpAndSettle();
    expect(spinner, findsNothing);
  });

  for (final (name, shown, saving) in [
    ('the save of another attachment shows nothing here', photo, report),
    (
      'an attachment without a reference shows no spinner while another one '
          'saves',
      null,
      photo,
    ),
  ]) {
    testWidgets(name, (tester) async {
      await show(tester, of: shown);
      unawaited(drive.controller.save(saving));
      await tester.pump();

      expect(spinner, findsNothing);
      expect(attachment, findsOneWidget);
      await finishSaved(tester);
    });
  }

  for (final size in const [Size(200, 120), Size(32, 32)]) {
    testWidgets('keeps the ${size.width}x${size.height} attachment in place, '
        'with its state', (tester) async {
      await show(tester, size: size);
      final idle = tester.getRect(find.byType(DriveSaveProgress));
      final state = tester.state(attachment);

      await savePhoto(tester);

      expect(spinner, findsOneWidget);
      expect(tester.getRect(find.byType(DriveSaveProgress)), idle);
      expect(tester.getRect(attachment), idle);
      expect(tester.state(attachment), same(state));
      await finishSaved(tester);
    });
  }

  testWidgets('lets taps through to the attachment', (tester) async {
    await show(tester);
    await savePhoto(tester);

    await tester.tapAt(tester.getCenter(spinner));
    expect(taps, 1);
    await finishSaved(tester);
  });
}
