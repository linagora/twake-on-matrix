// #1590: an audio file shows its name, duration and size, and a seekable bar
// while it is the current audio; a voice message seeks from its waveform.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderScope;
import 'package:flutter_test/flutter_test.dart';
import 'package:just_audio/just_audio.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:matrix/matrix.dart';
import 'package:matrix/src/models/timeline_chunk.dart';
import 'package:provider/provider.dart' show Provider;
import 'package:twake_chat/config/themes.dart';
import 'package:twake_chat/di/global/get_it_initializer.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/chat/events/audio_message/audio_play_extension.dart';
import 'package:twake_chat/pages/chat/events/audio_message/audio_player_widget.dart';
import 'package:twake_chat/utils/platform_infos.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';
import 'package:twake_chat/utils/size_string.dart';
import 'package:twake_chat/widgets/matrix.dart';

import '../../../../fake_client.dart';
import '../../../../providers/fake_active_user_id.dart';

const _size = 1258291;

Event _audio(Room room, String id, Map<String, Object?> content) => Event(
  content: {'msgtype': MessageTypes.Audio, 'url': 'mxc://x/$id', ...content},
  type: EventTypes.Message,
  eventId: id,
  senderId: '@bob:example.org',
  originServerTs: DateTime(2026, 12, 9),
  room: room,
);

Event _file(Room room) => _audio(room, 'file', {
  'body': 'Morning_podcast.mp3',
  'info': {'mimetype': 'audio/mpeg', 'size': _size, 'duration': 121000},
});

Event _voice(Room room) => _audio(room, 'voice', {
  'body': 'voice.ogg',
  'info': {'mimetype': 'audio/ogg', 'size': 4000},
  'org.matrix.msc1767.audio': {
    'duration': 12000,
    'waveform': [1, 512, 1024, 300],
  },
  'org.matrix.msc3245.voice': <String, Object?>{},
});

class _Player extends Fake implements AudioPlayer {
  _Player({required this.duration, required this.position});

  @override
  final Duration? duration;

  @override
  Duration position;

  final seeks = <Duration?>[];

  final stopped = Completer<void>();

  @override
  Future<void> stop() => stopped.future;

  @override
  Future<void> dispose() async {}

  Duration? get seekedTo => seeks.lastOrNull;

  @override
  bool get playing => true;

  @override
  double get speed => 1;

  @override
  Stream<Duration> get positionStream => const Stream.empty();

  @override
  Stream<PlayerState> get playerStateStream => const Stream.empty();

  @override
  Future<void> seek(Duration? position, {int? index}) async {
    seeks.add(position);
  }
}

class _FakeMatrix extends Fake implements MatrixState {
  @override
  AudioPlayer audioPlayer = _Player(duration: null, position: Duration.zero);

  @override
  final voiceMessageEvent = ValueNotifier<Event?>(null);

  @override
  final currentAudioStatus = ValueNotifier(AudioPlayerStatus.notDownloaded);

  @override
  late BuildContext context;

  @override
  String toString({DiagnosticLevel minLevel = DiagnosticLevel.info}) =>
      '_FakeMatrix';
}

void main() {
  late Room room;
  late Timeline timeline;
  late _FakeMatrix matrix;

  setUp(() {
    PlatformInfos.isTestingForIOS = true;
    getIt.registerSingleton(ResponsiveUtils());
    room = Room(
      id: '!r:example.org',
      client: Client('audio-widget-test', database: MockDatabase()),
    );
    timeline = Timeline(
      room: room,
      chunk: TimelineChunk(events: []),
    );
    matrix = _FakeMatrix();
  });

  tearDown(() async {
    PlatformInfos.isTestingForIOS = false;
    await getIt.reset();
  });

  Future<void> pump(WidgetTester tester, Event event) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [followFakeActiveUserId()],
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
                  return Scaffold(
                    body: Center(
                      // The bubble opens its menu on a long press.
                      child: GestureDetector(
                        onLongPress: () {},
                        child: AudioPlayerWidget(
                          event,
                          timeline: timeline,
                          color: Colors.black,
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  void play(Event event, _Player player) {
    matrix
      ..audioPlayer = player
      ..voiceMessageEvent.value = event
      ..currentAudioStatus.value = AudioPlayerStatus.downloaded;
  }

  testWidgets('an audio file shows its name on one line, duration and size', (
    tester,
  ) async {
    await pump(tester, _file(room));

    final name = tester.widget<Text>(find.text('Morning_podcast.mp3'));
    expect(name.maxLines, 1);
    expect(
      find.text(
        '${const Duration(seconds: 121).minuteSecondString} · ${_size.sizeString}',
      ),
      findsOneWidget,
    );
    expect(find.byKey(AudioPlayerWidget.seekBarKey), findsNothing);
  });

  testWidgets('the current audio file shows position and seeks on tap', (
    tester,
  ) async {
    final event = _file(room);
    final player = _Player(
      duration: const Duration(seconds: 120),
      position: const Duration(seconds: 30),
    );
    play(event, player);
    await pump(tester, event);

    expect(find.text('00:30 / 02:00'), findsOneWidget);
    await tester.tap(find.byKey(AudioPlayerWidget.seekBarKey));
    expect(player.seekedTo!.inSeconds, closeTo(60, 2));
  });

  testWidgets('the pin of a pinned audio message is a label, not a button', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    room.setState(
      StrippedStateEvent(
        type: EventTypes.RoomPinnedEvents,
        content: {
          'pinned': ['voice'],
        },
        senderId: '@bob:example.org',
        stateKey: '',
      ),
    );
    await pump(tester, _voice(room));

    final pin = tester.getSemantics(find.byIcon(Icons.push_pin_outlined));
    expect(pin.label, contains('Pin'));
    expect(pin, isNot(containsSemantics(isButton: true)));
    expect(pin, isNot(containsSemantics(hasEnabledState: true)));
    handle.dispose();
  });

  testWidgets('a voice message shows its waveform, not its file name', (
    tester,
  ) async {
    await pump(tester, _voice(room));

    expect(find.text('voice.ogg'), findsNothing);
    expect(find.byKey(AudioPlayerWidget.waveformKey), findsOneWidget);
  });

  testWidgets('a tap on the waveform of the current voice message seeks', (
    tester,
  ) async {
    final event = _voice(room);
    final player = _Player(
      duration: const Duration(seconds: 12),
      position: Duration.zero,
    );
    play(event, player);
    await pump(tester, event);

    await tester.tap(find.byKey(AudioPlayerWidget.waveformKey));
    expect(player.seekedTo!.inMilliseconds, closeTo(6000, 600));
  });

  testWidgets('showing a voice message leaves another download running', (
    tester,
  ) async {
    matrix
      ..voiceMessageEvent.value = _file(room)
      ..currentAudioStatus.value = AudioPlayerStatus.downloading;
    await pump(tester, _voice(room));

    expect(matrix.currentAudioStatus.value, AudioPlayerStatus.downloading);
  });

  testWidgets('a long press on the seek bar does not seek', (tester) async {
    final event = _file(room);
    final player = _Player(
      duration: const Duration(seconds: 120),
      position: const Duration(seconds: 30),
    );
    play(event, player);
    await pump(tester, event);

    await tester.longPress(find.byKey(AudioPlayerWidget.seekBarKey));
    expect(player.seeks, isEmpty);
  });

  testWidgets('a drag on the seek bar seeks once, where it ends', (
    tester,
  ) async {
    final event = _file(room);
    final player = _Player(
      duration: const Duration(seconds: 120),
      position: Duration.zero,
    );
    play(event, player);
    await pump(tester, event);

    final bar = find.byKey(AudioPlayerWidget.seekBarKey);
    final width = tester.getSize(bar).width;
    final gesture = await tester.startGesture(
      tester.getTopLeft(bar) + Offset(1, tester.getSize(bar).height / 2),
    );
    for (var i = 1; i <= 10; i++) {
      await gesture.moveBy(Offset(width * 0.075, 0));
      await tester.pump();
    }
    await gesture.up();
    await tester.pump();

    expect(player.seeks, hasLength(1));
    expect(player.seekedTo!.inSeconds, closeTo(90, 4));
  });

  testWidgets('a download in progress does not show the previous duration', (
    tester,
  ) async {
    final event = _audio(room, 'nodur', {
      'body': 'no_duration.mp3',
      'info': {'mimetype': 'audio/mpeg', 'size': _size},
    });
    matrix
      ..audioPlayer = _Player(
        duration: const Duration(minutes: 5),
        position: Duration.zero,
      )
      ..voiceMessageEvent.value = event
      ..currentAudioStatus.value = AudioPlayerStatus.downloading;
    await pump(tester, event);

    expect(find.textContaining('05:00'), findsNothing);
  });

  testWidgets('starting another audio does not show the previous duration', (
    tester,
  ) async {
    final event = _audio(room, 'nodur', {
      'body': 'no_duration.mp3',
      'info': {'mimetype': 'audio/mpeg', 'size': _size},
    });
    play(
      _file(room),
      _Player(duration: const Duration(minutes: 5), position: Duration.zero),
    );
    await pump(tester, event);

    unawaited(
      playVoiceMessage(
        tester.element(find.byType(AudioPlayerWidget)),
        matrix,
        event,
      ),
    );
    await tester.pump();

    expect(find.textContaining('05:00'), findsNothing);
  });

  testWidgets('a drag cut by the end of playback leaves no progress behind', (
    tester,
  ) async {
    final event = _voice(room);
    play(
      event,
      _Player(duration: const Duration(seconds: 12), position: Duration.zero),
    );
    await pump(tester, event);

    final waveform = find.byKey(AudioPlayerWidget.waveformKey);
    final gesture = await tester.startGesture(
      tester.getTopLeft(waveform) + const Offset(1, 5),
    );
    for (var i = 0; i < 10; i++) {
      await gesture.moveBy(Offset(tester.getSize(waveform).width / 10, 0));
      await tester.pump();
    }
    matrix
      ..voiceMessageEvent.value = null
      ..currentAudioStatus.value = AudioPlayerStatus.notDownloaded;
    await tester.pump();
    await gesture.up();
    await tester.pump();

    final played = tester
        .widgetList<Container>(
          find.descendant(of: waveform, matching: find.byType(Container)),
        )
        .where(
          (bar) =>
              (bar.decoration as BoxDecoration?)?.color ==
              LinagoraSysColors.material().primary,
        );
    expect(played, isEmpty);
  });

  testWidgets('a screen reader moves the seek bar by 10 %', (tester) async {
    final handle = tester.ensureSemantics();
    final event = _file(room);
    final player = _Player(
      duration: const Duration(seconds: 100),
      position: const Duration(seconds: 30),
    );
    play(event, player);
    await pump(tester, event);
    final bar = find.byKey(AudioPlayerWidget.seekBarKey);

    expect(
      tester.getSemantics(bar),
      containsSemantics(
        value: '30%',
        increasedValue: '40%',
        decreasedValue: '20%',
        hasIncreaseAction: true,
        hasDecreaseAction: true,
      ),
    );
    tester.semantics.increase(find.semantics.byValue('30%'));
    expect(player.seekedTo, const Duration(seconds: 40));
    tester.semantics.decrease(find.semantics.byValue('30%'));
    expect(player.seekedTo, const Duration(seconds: 20));
    handle.dispose();
  });

  testWidgets('a waveform that cannot seek has no adjust action', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await pump(tester, _voice(room));

    expect(
      tester.getSemantics(find.byKey(AudioPlayerWidget.waveformKey)),
      isNot(containsSemantics(hasIncreaseAction: true)),
    );
    expect(
      tester.getSemantics(find.byKey(AudioPlayerWidget.waveformKey)),
      isNot(containsSemantics(hasDecreaseAction: true)),
    );
    handle.dispose();
  });
}
