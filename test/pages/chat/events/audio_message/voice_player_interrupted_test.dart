import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/pages/chat/chat_audio_player_widget.dart';
import 'package:twake_chat/pages/chat/events/audio_message/audio_player_widget.dart';

import 'voice_player_harness.dart';

class _SlowDownload extends Event {
  _SlowDownload(Event event)
    : super(
        room: event.room,
        eventId: event.eventId,
        status: event.status,
        type: event.type,
        senderId: event.senderId,
        originServerTs: event.originServerTs,
        content: event.content,
      );

  final file = Completer<MatrixFile>();

  @override
  Future<MatrixFile> downloadAndDecryptAttachment({
    bool getThumbnail = false,
    Future<Uint8List> Function(Uri)? downloadCallback,
    bool fromLocalStoreOnly = false,
    bool skipScanner = false,
    void Function(int)? onDownloadProgress,
  }) => file.future;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory temp;
  late FakeAudioPlatform platform;
  late FakeMatrix matrix;
  late Room room;

  setUp(() {
    temp = Directory.systemTemp.createTempSync('voice_player');
    platform = FakeAudioPlatform()
      ..install(temp)
      ..holdLoadOf = 'a.ogg';
    matrix = FakeMatrix();
    room = voiceRoom(CacheDatabase());
  });

  tearDown(() => temp.deleteSync(recursive: true));

  Future<({Future<void> done})> startLoadingA(
    WidgetTester tester,
    BuildContext context,
  ) async {
    matrix.voiceMessageEvent.value = voiceEvent(room, 'a');
    matrix.currentAudioStatus.value = AudioPlayerStatus.downloaded;
    late Future<void> loading;
    await tester.runAsync(() async {
      loading = startVoicePlayer(context, matrix, File('${temp.path}/a.ogg'));
    });
    await settleAudio(tester);
    expect(platform.loads, hasLength(1), reason: 'A is loading');
    return (done: loading);
  }

  testWidgets('tapping B while A loads plays B and shows no error', (
    tester,
  ) async {
    final context = await pumpHost(tester);
    final loadingA = await startLoadingA(tester, context);
    final b = _SlowDownload(voiceEvent(room, 'b'));

    late Future<void> playingB;
    await tester.runAsync(() async {
      playingB = playVoiceMessage(context, matrix, b);
    });
    await settleAudio(tester);
    b.file.complete(MatrixFile(bytes: Uint8List(4), name: 'b.ogg'));
    await settleAudio(tester);
    await tester.runAsync(() => Future.wait([loadingA.done, playingB]));
    await tester.pump();

    expect(find.byType(SnackBar), findsNothing);
    expect(matrix.voiceMessageEvent.value?.eventId, 'b');
    expect(matrix.currentAudioStatus.value, AudioPlayerStatus.downloaded);
    expect(platform.loads.last, endsWith('b.ogg'));
    await tester.runAsync(() => matrix.audioPlayer.dispose());
  });

  testWidgets('a load that fails with no other request still shows the error', (
    tester,
  ) async {
    final context = await pumpHost(tester);
    final loadingA = await startLoadingA(tester, context);

    await tester.runAsync(() => matrix.audioPlayer.dispose());
    await settleAudio(tester);
    await tester.runAsync(() => loadingA.done);
    await tester.pump();

    expect(find.byType(SnackBar), findsOneWidget);
    expect(matrix.voiceMessageEvent.value, isNull);
    expect(matrix.currentAudioStatus.value, AudioPlayerStatus.notDownloaded);
  });

  testWidgets('closing the player while it loads shows no error', (
    tester,
  ) async {
    final context = await pumpHost(
      tester,
      child: ChatAudioPlayerWidget(matrix: matrix),
    );
    final loadingA = await startLoadingA(tester, context);

    await tester.tap(find.byIcon(Icons.close));
    await settleAudio(tester);
    await tester.runAsync(() => loadingA.done);
    await tester.pump();

    expect(find.byType(SnackBar), findsNothing);
    expect(find.byIcon(Icons.close), findsNothing);
    expect(matrix.voiceMessageEvent.value, isNull);
    expect(matrix.currentAudioStatus.value, AudioPlayerStatus.notDownloaded);
  });
}
