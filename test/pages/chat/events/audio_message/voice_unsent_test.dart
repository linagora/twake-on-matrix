import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/pages/chat/events/audio_message/audio_player_widget.dart';

import 'voice_player_harness.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory temp;
  late FakeAudioPlatform platform;
  late FakeMatrix matrix;
  late CacheDatabase database;

  setUp(() {
    temp = Directory.systemTemp.createTempSync('voice_unsent');
    platform = FakeAudioPlatform()..install(temp);
    matrix = FakeMatrix();
    database = CacheDatabase();
  });

  tearDown(() => temp.deleteSync(recursive: true));

  Future<Object?> play(WidgetTester tester, EventStatus status) async {
    final context = await pumpHost(tester);
    final event = voiceEvent(voiceRoom(database), 'voice', status: status);
    Object? thrown;
    late Future<void> playing;
    await tester.runAsync(() async {
      playing = playVoiceMessage(context, matrix, event).catchError((Object e) {
        thrown = e;
      });
    });
    await settleAudio(tester);
    await tester.runAsync(() => playing);
    return thrown;
  }

  for (final status in [EventStatus.sending, EventStatus.error]) {
    testWidgets('a ${status.name} voice message with a cached file plays', (
      tester,
    ) async {
      database.cached = Uint8List.fromList([1, 2, 3]);

      expect(await play(tester, status), isNull);

      expect(platform.loads, [endsWith('.ogg')]);
      expect(matrix.voiceMessageEvent.value?.eventId, 'voice');
      expect(database.removed, isEmpty);
      await tester.runAsync(() => matrix.audioPlayer.dispose());
    });

    testWidgets('a ${status.name} voice message missing from the cache is '
        'left alone', (tester) async {
      expect(await play(tester, status), isNull);

      expect(platform.loads, isEmpty);
      expect(database.removed, isEmpty, reason: 'the message is not cancelled');
      expect(matrix.voiceMessageEvent.value, isNull);
      expect(matrix.currentAudioStatus.value, AudioPlayerStatus.notDownloaded);
    });
  }
}
