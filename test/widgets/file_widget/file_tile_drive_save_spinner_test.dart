import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/config/themes.dart';
import 'package:twake_chat/domain/drive/entities/drive_save_outcome.dart';
import 'package:twake_chat/pages/drive_save/widgets/drive_save_progress.dart';
import 'package:twake_chat/presentation/model/chat/downloading_state_presentation_model.dart';
import 'package:twake_chat/widgets/file_widget/download_file_tile_widget.dart';
import 'package:twake_chat/widgets/file_widget/downloading_file_tile_widget.dart';

import '../../domain/drive/support/fake_drive_save.dart';
import '../../fake_client.dart';
import '../../pages/drive_save/support/drive_save_harness.dart';

const _toastLimit = Duration(seconds: 10);

void main() {
  late DriveSaveHarness drive;
  late Completer<DriveSaveOutcome> upload;
  late ValueNotifier<DownloadPresentationState> downloadState;

  final room = Room(
    id: photo.roomId,
    client: Client(
      'file-tile-drive-save-spinner-test',
      httpClient: FakeMatrixApi(),
      database: MockDatabase(),
    ),
  );
  final event = Event(
    content: const {
      'msgtype': MessageTypes.File,
      'body': 'plan.pdf',
      'url': 'mxc://example.org/a',
    },
    type: EventTypes.Message,
    eventId: photo.eventId,
    senderId: '@bob:example.org',
    originServerTs: DateTime.utc(2026, 12, 17),
    room: room,
  );
  final spinner = find.byKey(DriveSaveSpinner.spinnerKey);

  setUp(() {
    drive = DriveSaveHarness();
    downloadState = ValueNotifier(const NotDownloadPresentationState());
  });

  tearDown(() => downloadState.dispose());

  Future<void> show(WidgetTester tester, Widget tile) {
    upload = Completer();
    drive.uploads.onUpload = () => upload.future;
    return drive.pump(
      tester,
      Builder(
        builder: (context) => Theme(
          data: TwakeThemes.buildTheme(context, Brightness.light),
          child: tile,
        ),
      ),
    );
  }

  Future<void> showSaving(WidgetTester tester, Widget tile) async {
    await show(tester, tile);
    unawaited(drive.controller.save(photo));
    await tester.pump();
  }

  for (final (name, tileOf) in <(String, Widget Function(Event? event))>[
    (
      'download',
      (event) => DownloadFileTileWidget(
        mimeType: 'application/pdf',
        filename: 'plan.pdf',
        downloadFileStateNotifier: downloadState,
        event: event,
      ),
    ),
    (
      'downloading',
      (event) => DownloadingFileTileWidget(
        mimeType: 'application/pdf',
        filename: 'plan.pdf',
        downloadFileStateNotifier: downloadState,
        event: event,
      ),
    ),
  ]) {
    testWidgets('the $name tile shows the spinner while its file saves', (
      tester,
    ) async {
      await showSaving(tester, tileOf(event));

      expect(spinner, findsOneWidget);
      upload.complete(const DriveSaved(savedPhoto));
      await tester.pump(const Duration(seconds: 1));
      expect(spinner, findsNothing);
      await tester.pump(_toastLimit);
    });

    testWidgets('the $name tile without an event shows no spinner', (
      tester,
    ) async {
      await showSaving(tester, tileOf(null));

      expect(spinner, findsNothing);
      upload.complete(const DriveSaved(savedPhoto));
      await tester.pump(_toastLimit);
    });
  }
}
