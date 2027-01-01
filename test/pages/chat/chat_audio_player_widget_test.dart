// #1590: the mini-player names an audio file, and the sender of a voice
// message.

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_svg/flutter_svg.dart';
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

  _Player({this.playing = true, this.speed = 1});

  @override
  final bool playing;

  @override
  final double speed;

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
    double speed = 1,
    Brightness brightness = Brightness.light,
  }) async {
    final matrix = _FakeMatrix()
      ..audioPlayer = _Player(playing: playing, speed: speed)
      ..voiceMessageEvent.value = event;
    await tester.pumpWidget(
      Builder(
        builder: (context) => MaterialApp(
          theme: TwakeThemes.buildTheme(context, brightness),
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

  // #4263: the button was a white box with a light grey label in dark theme.
  for (final brightness in Brightness.values) {
    for (final speed in [0.5, 1.0, 1.5, 2.0]) {
      testWidgets('the ${speed}x button follows the ${brightness.name} theme', (
        tester,
      ) async {
        await pump(tester, audio({}), speed: speed, brightness: brightness);
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 100)),
        );
        await tester.pump();

        final button = find.byType(SvgPicture);
        final scheme = Theme.of(tester.element(button)).colorScheme;
        expect(tester.getSize(button), const Size(24, 20));

        final surface = scheme.surfaceContainerLowest;
        final colors = await _paintedColors(tester, button, surface);
        // Between the border and the label.
        expect(colors.background, surface);
        // The colour of the file name and of the close button next to it.
        final label = Color.alphaBlend(scheme.onSurfaceVariant, surface);
        expect(colors.label, isSameColorAs(label, threshold: 0.02));
      });
    }
  }
}

double _contrast(Color a, Color b) {
  final x = a.computeLuminance() + 0.05;
  final y = b.computeLuminance() + 0.05;
  return x > y ? x / y : y / x;
}

/// Draws the picture of [svg] over [surface] and reads its pixels: the one
/// between border and label, and the one of the label that stands out most.
Future<({Color background, Color label})> _paintedColors(
  WidgetTester tester,
  Finder svg,
  Color surface,
) async {
  const ratio = 4;
  final boundary = GlobalKey();
  final picture = tester.widget<SvgPicture>(svg);
  await tester.pumpWidget(
    Center(
      child: RepaintBoundary(
        key: boundary,
        child: ColoredBox(color: surface, child: picture),
      ),
    ),
  );
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 100)),
  );
  await tester.pump();
  final render =
      boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  final (width, bytes) = (await tester.runAsync(() async {
    final image = await render.toImage(pixelRatio: ratio.toDouble());
    return (image.width, (await image.toByteData())!);
  }))!;
  Color pixel(int x, int y) {
    final i = (y * width + x) * 4;
    return Color.fromARGB(
      bytes.getUint8(i + 3),
      bytes.getUint8(i),
      bytes.getUint8(i + 1),
      bytes.getUint8(i + 2),
    );
  }

  var label = surface;
  // The label sits in rows 6 to 14, inside the border.
  for (var y = 6 * ratio; y < 14 * ratio; y++) {
    for (var x = 3 * ratio; x < 21 * ratio; x++) {
      final color = pixel(x, y);
      if (_contrast(color, surface) > _contrast(label, surface)) label = color;
    }
  }
  return (background: pixel(3 * ratio, 3 * ratio), label: label);
}
