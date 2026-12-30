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

  _Player({this.playing = true, this.playError});

  final Object? playError;

  @override
  Future<void> play() async {
    if (playError case final error?) throw error;
  }

  @override
  final bool playing;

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

  Future<void> pump(
    WidgetTester tester,
    Event event, {
    bool playing = true,
    Object? playError,
  }) async {
    final matrix = _FakeMatrix()
      ..audioPlayer = _Player(playing: playing, playError: playError)
      ..voiceMessageEvent.value = event;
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

  String nameOfButton(WidgetTester tester, IconData icon) {
    final node = tester.getSemantics(find.byIcon(icon));
    expect(node, containsSemantics(isButton: true, hasTapAction: true));
    return node.label;
  }

  testWidgets('the close button has a name', (tester) async {
    final handle = tester.ensureSemantics();
    await pump(tester, audio({}));

    expect(nameOfButton(tester, Icons.close), isNotEmpty);
    handle.dispose();
  });

  testWidgets('the play and pause button is named after what it does', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await pump(tester, audio({}));
    final pause = nameOfButton(tester, Icons.pause_outlined);
    await tester.pumpWidget(const SizedBox());
    await pump(tester, audio({}), playing: false);
    final play = nameOfButton(tester, Icons.play_arrow);

    expect(pause, isNotEmpty);
    expect(play, isNotEmpty);
    expect(play, isNot(pause));
    handle.dispose();
  });

  testWidgets('a player that cannot resume tells the user', (tester) async {
    await pump(
      tester,
      audio({}),
      playing: false,
      playError: PlayerException(0, 'Source error', 0),
    );

    await tester.tap(find.byIcon(Icons.play_arrow));
    await tester.pump();

    expect(tester.takeException(), isNull);
    expect(find.byType(SnackBar), findsOneWidget);
  });

  testWidgets('a resume interrupted by another tap stays silent', (
    tester,
  ) async {
    await pump(
      tester,
      audio({}),
      playing: false,
      playError: PlayerInterruptedException('Connection aborted'),
    );

    await tester.tap(find.byIcon(Icons.play_arrow));
    await tester.pump();

    expect(tester.takeException(), isNull);
    expect(find.byType(SnackBar), findsNothing);
  });
}
