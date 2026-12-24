import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:just_audio/just_audio.dart';
import 'package:matrix/matrix.dart';
import 'package:matrix/src/models/timeline_chunk.dart';
import 'package:provider/provider.dart' show Provider;
import 'package:twake_chat/config/themes.dart';
import 'package:twake_chat/di/global/get_it_initializer.dart';
import 'package:twake_chat/domain/drive/entities/drive_attachment_ref.dart';
import 'package:twake_chat/domain/drive/entities/drive_save_outcome.dart';
import 'package:twake_chat/pages/chat/events/audio_message/audio_player_widget.dart';
import 'package:twake_chat/pages/chat/events/message_content.dart';
import 'package:twake_chat/pages/drive_save/widgets/drive_save_progress.dart';
import 'package:twake_chat/utils/manager/download_manager/download_manager.dart';
import 'package:twake_chat/utils/platform_infos.dart';
import 'package:twake_chat/widgets/twake_components/twake_loading/twake_progress_indicator.dart';
import 'package:twake_chat/widgets/matrix.dart';

import '../../../domain/drive/support/fake_drive_save.dart';
import '../../../fake_client.dart';
import '../../drive_save/support/drive_save_harness.dart';

class _FakeDownloadManager implements DownloadManager {
  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class _FakeMatrix extends Fake implements MatrixState {
  @override
  AudioPlayer get audioPlayer => throw UnimplementedError();

  @override
  final voiceMessageEvent = ValueNotifier<Event?>(null);

  @override
  final currentAudioStatus = ValueNotifier(AudioPlayerStatus.notDownloaded);

  @override
  String toString({DiagnosticLevel minLevel = DiagnosticLevel.info}) =>
      '_FakeMatrix';
}

void main() {
  late DriveSaveHarness drive;
  late Completer<DriveSaveOutcome> upload;
  late Room room;

  final spinner = find.byKey(DriveSaveSpinner.spinnerKey);

  setUp(() {
    PlatformInfos.isTestingForIOS = true;
    drive = DriveSaveHarness();
    getIt.registerSingleton<DownloadManager>(_FakeDownloadManager());
    room = Room(
      id: photo.roomId,
      client: Client('drive-save-spinner-test', database: MockDatabase()),
    );
  });

  tearDown(() => PlatformInfos.isTestingForIOS = false);

  Event message(DriveAttachmentRef ref, Map<String, Object?> content) => Event(
    content: {'url': 'mxc://x/a', ...content},
    type: EventTypes.Message,
    eventId: ref.eventId,
    senderId: '@bob:example.org',
    originServerTs: DateTime(2026, 12, 17),
    room: room,
  );

  Event file() => message(photo, {
    'msgtype': MessageTypes.File,
    'body': 'report.pdf',
    'filename': 'report.pdf',
    'info': {'mimetype': 'application/pdf', 'size': 1000},
  });

  Event audio() => message(report, {
    'msgtype': MessageTypes.Audio,
    'body': 'song.mp3',
    'filename': 'song.mp3',
    'info': {'mimetype': 'audio/mpeg', 'size': 1000},
  });

  Future<void> show(WidgetTester tester, Event event) async {
    await drive.pump(
      tester,
      Provider<MatrixState>.value(
        value: _FakeMatrix(),
        child: Builder(
          builder: (context) => Theme(
            data: TwakeThemes.buildTheme(context, Brightness.light),
            child: Align(
              alignment: Alignment.topLeft,
              child: MessageContent(
                event,
                videoCallBaseUrl: null,
                textColor: Colors.black,
                endOfBubbleWidget: const SizedBox.shrink(),
                ownMessage: false,
                timeline: Timeline(
                  room: room,
                  chunk: TimelineChunk(events: [event]),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  Future<void> startSaving(WidgetTester tester, DriveAttachmentRef ref) async {
    upload = Completer();
    drive.uploads.onUpload = () => upload.future;
    unawaited(drive.controller.save(ref));
    await tester.pump();
  }

  Future<void> finishSaving(WidgetTester tester) async {
    upload.complete(const DriveSaved(savedPhoto));
    await tester.pumpAndSettle();
  }

  void expectSpinnerOnLeadingOnly(WidgetTester tester, Finder label) {
    final leading = find
        .ancestor(of: spinner, matching: find.byType(Stack))
        .first;
    expect(spinner, findsOneWidget);
    expect(leading, findsOneWidget);
    expect(tester.getCenter(spinner), tester.getCenter(leading));
    expect(tester.getSize(spinner), tester.getSize(leading));
    expect(
      tester.getSize(
        find.descendant(
          of: spinner,
          matching: find.byType(TwakeProgressIndicator),
        ),
      ),
      Size.square(TwakeProgressIndicatorSize.large.dimension),
    );
    expect(
      tester.getRect(spinner).right,
      lessThanOrEqualTo(tester.getRect(label).left),
    );
  }

  testWidgets('a file being saved shows the spinner over its icon, '
      'not over its name, and nothing moves', (tester) async {
    await show(tester, file());
    final name = find.text('report.pdf', findRichText: true);
    final idleName = tester.getRect(name);

    await startSaving(tester, photo);

    expectSpinnerOnLeadingOnly(tester, name);
    expect(tester.getRect(name), idleName);
    await finishSaving(tester);
    expect(spinner, findsNothing);
  });

  testWidgets('an audio being saved shows the spinner over its play button, '
      'not over its name, and nothing moves', (tester) async {
    await show(tester, audio());
    final playButton = find.byIcon(Icons.play_arrow);
    final name = find.text('song.mp3');
    final idleButton = tester.getRect(playButton);
    final idleName = tester.getRect(name);

    await startSaving(tester, report);

    expectSpinnerOnLeadingOnly(tester, name);
    expect(tester.getCenter(spinner), tester.getCenter(playButton));
    expect(tester.getRect(playButton), idleButton);
    expect(tester.getRect(name), idleName);
    await finishSaving(tester);
    expect(spinner, findsNothing);
  });
}
