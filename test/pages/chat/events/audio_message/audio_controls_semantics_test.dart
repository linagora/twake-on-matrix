// A03: the play/pause control of a voice message is a button of its own,
// named after what it will do, not a tap area merged into the bubble.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderScope;
import 'package:flutter_test/flutter_test.dart';
import 'package:just_audio/just_audio.dart';
import 'package:matrix/matrix.dart';
import 'package:matrix/src/models/timeline_chunk.dart';
import 'package:provider/provider.dart' show Provider;
import 'package:twake_chat/config/themes.dart';
import 'package:twake_chat/di/global/get_it_initializer.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/chat/chat_audio_player_widget.dart';
import 'package:twake_chat/pages/chat/events/audio_message/audio_player_widget.dart';
import 'package:twake_chat/utils/platform_infos.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';
import 'package:twake_chat/widgets/matrix.dart';

import '../../../../fake_client.dart';

const _play = 'Play voice message';
const _pause = 'Pause voice message';

class _Player extends Fake implements AudioPlayer {
  final _state = StreamController<PlayerState>.broadcast();
  final _speeds = StreamController<double>.broadcast();

  @override
  bool playing = false;

  @override
  double speed = 1;

  @override
  Duration? get duration => const Duration(seconds: 30);

  @override
  Duration get position => const Duration(seconds: 3);

  @override
  Stream<Duration> get positionStream => const Stream.empty();

  @override
  Stream<PlayerState> get playerStateStream => _state.stream;

  @override
  Stream<double> get speedStream => _speeds.stream;

  @override
  Future<void> play() async {
    playing = true;
    _state.add(PlayerState(true, ProcessingState.ready));
  }

  @override
  Future<void> pause() async {
    playing = false;
    _state.add(PlayerState(false, ProcessingState.ready));
  }

  @override
  Future<void> setSpeed(double value) async {
    speed = value;
    _speeds.add(value);
  }

  @override
  Future<void> stop() async {}

  @override
  Future<void> dispose() async {}
}

class _FakeMatrix extends Fake implements MatrixState {
  @override
  AudioPlayer audioPlayer = _Player();

  @override
  final voiceMessageEvent = ValueNotifier<Event?>(null);

  @override
  final currentAudioStatus = ValueNotifier(AudioPlayerStatus.downloaded);

  @override
  late BuildContext context;

  @override
  void cancelAudioPlayerAutoDispose() {}

  @override
  String toString({DiagnosticLevel minLevel = DiagnosticLevel.info}) =>
      '_FakeMatrix';
}

void main() {
  late Room room;
  late Timeline timeline;
  late _FakeMatrix matrix;
  late _Player player;
  late Event voice;

  setUp(() {
    PlatformInfos.isTestingForIOS = true;
    getIt.registerSingleton(ResponsiveUtils());
    room = Room(
      id: '!r:example.org',
      client: Client('audio-semantics-test', database: MockDatabase()),
    );
    timeline = Timeline(
      room: room,
      chunk: TimelineChunk(events: []),
    );
    voice = Event(
      content: {
        'msgtype': MessageTypes.Audio,
        'url': 'mxc://x/voice',
        'body': 'voice.ogg',
        'info': {'mimetype': 'audio/ogg', 'size': 4000},
        'org.matrix.msc1767.audio': {
          'duration': 12000,
          'waveform': [1, 512, 1024, 300],
        },
        'org.matrix.msc3245.voice': <String, Object?>{},
      },
      type: EventTypes.Message,
      eventId: r'$voice',
      senderId: '@bob:example.org',
      originServerTs: DateTime(2026, 12, 9),
      room: room,
    );
    matrix = _FakeMatrix();
    player = matrix.audioPlayer as _Player;
    matrix.voiceMessageEvent.value = voice;
  });

  tearDown(() async {
    PlatformInfos.isTestingForIOS = false;
    await getIt.reset();
  });

  Widget app(Widget Function(BuildContext) body) => ProviderScope(
    child: Provider<MatrixState>.value(
      value: matrix,
      child: Builder(
        builder: (context) => MaterialApp(
          theme: TwakeThemes.buildTheme(context, Brightness.light),
          localizationsDelegates: L10n.localizationsDelegates,
          supportedLocales: L10n.supportedLocales,
          home: Builder(
            builder: (context) {
              matrix.context = context;
              return Scaffold(body: Center(child: body(context)));
            },
          ),
        ),
      ),
    ),
  );

  Future<void> pumpInline(WidgetTester tester) async {
    await tester.pumpWidget(
      app(
        (_) => GestureDetector(
          onLongPress: () {},
          child: AudioPlayerWidget(voice, timeline: timeline),
        ),
      ),
    );
    await tester.pump();
  }

  Future<void> pumpMini(WidgetTester tester) async {
    await tester.pumpWidget(app((_) => ChatAudioPlayerWidget(matrix: matrix)));
    await tester.pump();
  }

  group('the voice message in the timeline', () {
    testWidgets('has a play button of its own, named for its action', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await pumpInline(tester);

      expect(
        tester.getSemantics(find.bySemanticsLabel(_play)),
        containsSemantics(
          label: _play,
          isButton: true,
          hasTapAction: true,
          hasFocusAction: true,
        ),
      );
      handle.dispose();
    });

    testWidgets('the button reads Pause once it is activated', (tester) async {
      final handle = tester.ensureSemantics();
      await pumpInline(tester);

      tester.semantics.tap(find.semantics.byLabel(_play));
      await tester.pump();

      expect(player.playing, isTrue);
      expect(find.bySemanticsLabel(_play), findsNothing);
      expect(
        tester.getSemantics(find.bySemanticsLabel(_pause)),
        containsSemantics(label: _pause, isButton: true),
      );
      handle.dispose();
    });

    testWidgets('the button reads Play again once it is paused', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      player.playing = true;
      await pumpInline(tester);

      tester.semantics.tap(find.semantics.byLabel(_pause));
      await tester.pump();

      expect(player.playing, isFalse);
      expect(find.bySemanticsLabel(_play), findsOneWidget);
      handle.dispose();
    });

    testWidgets('its name and tap target pass the guidelines', (tester) async {
      final handle = tester.ensureSemantics();
      await pumpInline(tester);

      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      handle.dispose();
    });
  });

  group('the persistent mini player', () {
    testWidgets('has a play button of its own, named for its action', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await pumpMini(tester);

      expect(
        tester.getSemantics(find.bySemanticsLabel(_play)),
        containsSemantics(label: _play, isButton: true, hasTapAction: true),
      );
      handle.dispose();
    });

    testWidgets('the button reads Pause once it is activated', (tester) async {
      final handle = tester.ensureSemantics();
      await pumpMini(tester);

      tester.semantics.tap(find.semantics.byLabel(_play));
      await tester.pump();

      expect(player.playing, isTrue);
      expect(find.bySemanticsLabel(_pause), findsOneWidget);
      handle.dispose();
    });

    testWidgets('has a named Close player button that closes it', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await pumpMini(tester);

      expect(
        tester.getSemantics(find.bySemanticsLabel('Close player')),
        containsSemantics(
          label: 'Close player',
          isButton: true,
          hasTapAction: true,
        ),
      );
      tester.semantics.tap(find.semantics.byLabel('Close player'));
      await tester.pump();

      expect(matrix.voiceMessageEvent.value, isNull);
      handle.dispose();
    });

    testWidgets('the speed button announces the current rate as its value', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await pumpMini(tester);

      expect(
        tester.getSemantics(find.bySemanticsLabel('Playback speed')),
        containsSemantics(
          label: 'Playback speed',
          value: '1x',
          isButton: true,
          hasTapAction: true,
        ),
      );

      tester.semantics.tap(find.semantics.byLabel('Playback speed'));
      await tester.pump();

      expect(player.speed, 1.5);
      expect(
        tester.getSemantics(find.bySemanticsLabel('Playback speed')),
        containsSemantics(label: 'Playback speed', value: '1.5x'),
      );
      handle.dispose();
    });

    testWidgets('every control has a name and a tap target', (tester) async {
      final handle = tester.ensureSemantics();
      await pumpMini(tester);

      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      handle.dispose();
    });
  });
}
