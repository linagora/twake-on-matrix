// Sentry TM: the SDK keeps no copy of an unsent voice message, asking for its
// file throws and cancels the message. Playing it must not fetch anything.
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:just_audio/just_audio.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/pages/chat/events/audio_message/audio_player_widget.dart';
import 'package:twake_chat/widgets/matrix.dart';

import '../../../../fake_client.dart';

class _IdlePlayer extends Fake implements AudioPlayer {
  @override
  Future<void> stop() async {}

  @override
  Future<void> dispose() async {}
}

class _FakeMatrix extends Fake implements MatrixState {
  @override
  AudioPlayer audioPlayer = _IdlePlayer();

  @override
  final voiceMessageEvent = ValueNotifier<Event?>(null);

  @override
  final currentAudioStatus = ValueNotifier(AudioPlayerStatus.notDownloaded);

  @override
  String toString({DiagnosticLevel minLevel = DiagnosticLevel.info}) =>
      '_FakeMatrix';
}

class _CountingEvent extends Event {
  _CountingEvent({required super.room, required super.status})
    : super(
        content: {
          'msgtype': MessageTypes.Audio,
          'body': 'voice.ogg',
          'url': 'mxc://x/voice',
        },
        type: EventTypes.Message,
        eventId: 'voice',
        senderId: '@me:example.org',
        originServerTs: DateTime(2026, 12, 18),
      );

  int downloads = 0;

  @override
  Future<MatrixFile> downloadAndDecryptAttachment({
    bool getThumbnail = false,
    Future<Uint8List> Function(Uri)? downloadCallback,
    bool fromLocalStoreOnly = false,
    bool skipScanner = false,
    void Function(int)? onDownloadProgress,
  }) async {
    downloads++;
    throw Exception('download');
  }
}

void main() {
  late Room room;
  late BuildContext context;

  setUp(() {
    room = Room(
      id: '!r:example.org',
      client: Client('voice-unsent-test', database: MockDatabase()),
    );
  });

  Future<void> pump(WidgetTester tester) => tester.pumpWidget(
    MaterialApp(
      home: Builder(
        builder: (c) {
          context = c;
          return const SizedBox();
        },
      ),
    ),
  );

  testWidgets('an unsent voice message is not fetched', (tester) async {
    await pump(tester);
    final event = _CountingEvent(room: room, status: EventStatus.error);

    await tester.runAsync(
      () => playVoiceMessage(context, _FakeMatrix(), event),
    );

    expect(event.downloads, 0);
  });

  testWidgets('a sent voice message is fetched (control)', (tester) async {
    await pump(tester);
    final event = _CountingEvent(room: room, status: EventStatus.synced);

    await tester.runAsync(
      () => playVoiceMessage(context, _FakeMatrix(), event).catchError((_) {}),
    );

    expect(event.downloads, 1);
  });
}
