// #1590: an audio above 20 MB shows as a file to download, and a caption
// that differs from the file name shows with the audio.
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
import 'package:twake_chat/pages/chat/events/audio_message/audio_player_widget.dart';
import 'package:twake_chat/pages/chat/events/message_content.dart';
import 'package:twake_chat/pages/chat/events/message_download_content.dart';
import 'package:twake_chat/utils/manager/download_manager/download_manager.dart';
import 'package:twake_chat/utils/platform_infos.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';
import 'package:twake_chat/widgets/matrix.dart';

import '../../../fake_client.dart';
import '../../../providers/fake_active_user_id.dart';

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
  late Room room;

  setUp(() {
    PlatformInfos.isTestingForIOS = true;
    getIt.registerSingleton(ResponsiveUtils());
    getIt.registerSingleton<DownloadManager>(_FakeDownloadManager());
    room = Room(
      id: '!r:example.org',
      client: Client('message-content-audio-test', database: MockDatabase()),
    );
  });

  tearDown(() async {
    PlatformInfos.isTestingForIOS = false;
    await getIt.reset();
  });

  Event audio({required int size, String body = 'song.mp3'}) => Event(
    content: {
      'msgtype': MessageTypes.Audio,
      'url': 'mxc://x/a',
      'body': body,
      'filename': 'song.mp3',
      'info': {'mimetype': 'audio/mpeg', 'size': size},
    },
    type: EventTypes.Message,
    eventId: r'$a',
    senderId: '@bob:example.org',
    originServerTs: DateTime(2026, 12, 9),
    room: room,
  );

  Future<void> pump(WidgetTester tester, Event event) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [followFakeActiveUserId()],
        child: Provider<MatrixState>.value(
          value: _FakeMatrix(),
          child: Builder(
            builder: (context) => MaterialApp(
              theme: TwakeThemes.buildTheme(context, Brightness.light),
              localizationsDelegates: L10n.localizationsDelegates,
              supportedLocales: L10n.supportedLocales,
              home: Scaffold(
                body: MessageContent(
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
      ),
    );
    await tester.pump();
  }

  testWidgets('an audio up to 20 MB plays in the bubble', (tester) async {
    await pump(tester, audio(size: 20 * 1024 * 1024));

    expect(find.byType(AudioPlayerWidget), findsOneWidget);
    expect(find.byType(MessageDownloadContent), findsNothing);
  });

  testWidgets('an audio above 20 MB shows as a file to download', (
    tester,
  ) async {
    await pump(tester, audio(size: 20 * 1024 * 1024 + 1));

    expect(find.byType(AudioPlayerWidget), findsNothing);
    expect(find.byType(MessageDownloadContent), findsOneWidget);
  });

  testWidgets('a caption shows in the audio player', (tester) async {
    await pump(tester, audio(size: 1000, body: 'Interview, part 1'));

    expect(
      find.descendant(
        of: find.byType(AudioPlayerWidget),
        matching: find.textContaining('Interview, part 1', findRichText: true),
      ),
      findsOneWidget,
    );
  });
}
