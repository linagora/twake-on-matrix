// #1590: the mini-player names an audio file, and the sender of a voice
// message.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:just_audio/just_audio.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/config/themes.dart';
import 'package:twake_chat/di/global/get_it_initializer.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/chat/chat_audio_player_widget.dart';
import 'package:twake_chat/pages/chat/events/audio_message/audio_player_widget.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';
import 'package:twake_chat/widgets/matrix.dart';

import '../../fake_client.dart';

class _Player extends Fake implements AudioPlayer {
  @override
  Duration? get duration => const Duration(seconds: 30);

  @override
  Duration get position => const Duration(seconds: 3);

  @override
  bool get playing => true;

  @override
  double get speed => 1;

  @override
  Stream<Duration> get positionStream => const Stream.empty();

  @override
  Stream<PlayerState> get playerStateStream => const Stream.empty();

  @override
  Stream<double> get speedStream => const Stream.empty();
}

class _FakeMatrix extends Fake implements MatrixState {
  @override
  AudioPlayer audioPlayer = _Player();

  @override
  final voiceMessageEvent = ValueNotifier<Event?>(null);

  @override
  final currentAudioStatus = ValueNotifier(AudioPlayerStatus.downloaded);

  @override
  String toString({DiagnosticLevel minLevel = DiagnosticLevel.info}) =>
      '_FakeMatrix';
}

void main() {
  late Room room;

  setUp(() {
    getIt.registerSingleton(ResponsiveUtils());
    room = Room(
      id: '!r:example.org',
      client: Client('mini-player-test', database: MockDatabase()),
    );
  });

  tearDown(() => getIt.reset());

  Event audio(Map<String, Object?> content) => Event(
    content: {
      'msgtype': MessageTypes.Audio,
      'url': 'mxc://x/a',
      'body': 'Recording.ogg',
      ...content,
    },
    type: EventTypes.Message,
    eventId: r'$a',
    senderId: '@bob:example.org',
    originServerTs: DateTime(2026, 12, 9),
    room: room,
  );

  Future<void> pump(WidgetTester tester, Event event) async {
    final matrix = _FakeMatrix()..voiceMessageEvent.value = event;
    await tester.pumpWidget(
      Builder(
        builder: (context) => MaterialApp(
          theme: TwakeThemes.buildTheme(context, Brightness.light),
          localizationsDelegates: L10n.localizationsDelegates,
          supportedLocales: L10n.supportedLocales,
          home: Scaffold(body: ChatAudioPlayerWidget(matrix: matrix)),
        ),
      ),
    );
    await tester.pump();
  }

  testWidgets('an audio file shows its file name', (tester) async {
    await pump(tester, audio({}));

    expect(find.text('Recording.ogg'), findsOneWidget);
  });

  testWidgets('a voice message without a waveform shows its sender', (
    tester,
  ) async {
    await pump(
      tester,
      audio({'org.matrix.msc3245.voice': <String, Object?>{}}),
    );

    expect(find.text('Recording.ogg'), findsNothing);
    expect(find.text('Bob  00:03'), findsOneWidget);
  });
}
