// A voice message the platform player cannot open ends back at "not
// downloaded" with an error message and no crash.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:just_audio/just_audio.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/chat/events/audio_message/audio_player_widget.dart';
import 'package:twake_chat/widgets/matrix.dart';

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

  @override
  void setupAudioPlayerAutoDispose({VoidCallback? onCompleted}) {}
}

void main() {
  late _FakeMatrix matrix;
  late BuildContext context;

  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    matrix = _FakeMatrix();
    // The platform side of just_audio: alive, but unable to load any file.
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('com.ryanheise.just_audio.methods'),
          (call) async => <String, Object?>{},
        );
  });

  Future<void> pump(WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: L10n.localizationsDelegates,
        supportedLocales: L10n.supportedLocales,
        home: Scaffold(
          body: Builder(
            builder: (c) {
              context = c;
              return const SizedBox();
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('a file the player cannot open resets the state, shows an '
      'error and throws nothing', (tester) async {
    await pump(tester);
    matrix.currentAudioStatus.value = AudioPlayerStatus.downloaded;

    await tester.runAsync(
      () => startVoicePlayer(context, matrix, File('/does/not/exist.ogg')),
    );
    await tester.pump();

    expect(matrix.currentAudioStatus.value, AudioPlayerStatus.notDownloaded);
    expect(matrix.voiceMessageEvent.value, isNull);
    expect(find.byType(SnackBar), findsOneWidget);
    expect(find.text(L10n.of(context)!.couldNotPlayAudioFile), findsOneWidget);
  });
}
