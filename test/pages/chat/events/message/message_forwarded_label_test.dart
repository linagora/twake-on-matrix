// ignore_for_file: implementation_imports

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:matrix/matrix.dart';
import 'package:matrix/src/models/timeline_chunk.dart';
import 'package:twake_chat/config/themes.dart';
import 'package:twake_chat/di/global/get_it_initializer.dart';
import 'package:twake_chat/domain/drive/entities/drive_config.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/chat/events/message/message_content_with_timestamp_builder.dart';
import 'package:twake_chat/pages/chat/events/message_time.dart';
import 'package:twake_chat/pages/forward/widgets/forwarded_label.dart';
import 'package:twake_chat/providers/drive_config_provider.dart';
import 'package:twake_chat/utils/custom_scroll_behaviour.dart';
import 'package:twake_chat/utils/manager/upload_manager/upload_manager.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/media_album_context_extension.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';
import 'package:twake_chat/pages/chat/events/images_builder/media_album_scope.dart';
import 'package:twake_chat/widgets/theme_builder.dart';

import '../../../../fake_client.dart';

class _FakeUploadManager implements UploadManager {
  @override
  Future<MatrixFile?> getMatrixFile(
    String eventId, {
    required Room room,
  }) async => null;

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class _FakeClient extends Client {
  _FakeClient()
    : super(
        'message-forwarded-label-test',
        httpClient: FakeMatrixApi(),
        database: MockDatabase(),
      );

  @override
  String? get userID => '@alice:example.org';
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final client = _FakeClient();
  final room = Room(id: '!room:example.org', client: client);
  const mark = {'app.twake.chat.forwarded': <String, Object?>{}};
  const text = {'msgtype': MessageTypes.Text, 'body': 'ok'};
  const image = {
    'msgtype': MessageTypes.Image,
    'body': 'a.png',
    'info': {'h': 400, 'mimetype': 'image/png', 'size': 68, 'w': 400},
    'url': 'mxc://example.org/a',
  };

  setUp(() {
    getIt.registerSingleton(ResponsiveUtils());
    getIt.registerSingleton<UploadManager>(_FakeUploadManager());
  });

  tearDown(() async {
    await getIt.reset();
  });

  Event message(
    Map<String, Object?> content, {
    String id = r'$m',
    String sender = '@alice:example.org',
    Map<String, Object?>? unsigned,
  }) => Event(
    content: content,
    type: EventTypes.Message,
    eventId: id,
    senderId: sender,
    originServerTs: DateTime.fromMillisecondsSinceEpoch(1432735824653),
    status: EventStatus.synced,
    unsigned: unsigned,
    room: room,
  );

  Future<void> pumpBubble(
    WidgetTester tester,
    Event event, {
    List<Event> others = const [],
    List<Event>? album,
    Widget? threadCard,
    bool inThread = false,
    double width = 390,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = Size(width, 2000);
    addTearDown(tester.view.reset);
    final isHoverNotifier = ValueNotifier<String?>(null);
    addTearDown(isHoverNotifier.dispose);
    final bubble = MessageContentWithTimestampBuilder(
      event: event,
      timeline: Timeline(
        room: room,
        chunk: TimelineChunk(events: [event, ...others]),
      ),
      isHoverNotifier: isHoverNotifier,
      listHorizontalActionMenu: const [],
      maxWidth: width,
      listActions: const [],
      threadCard: threadCard,
      inThread: inThread,
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          driveConfigProvider.overrideWithValue(
            const DriveConfig(ssoUrl: '', ssoClientId: ''),
          ),
        ],
        child: ThemeBuilder(
          builder: (context, themeMode, primaryColor) => MaterialApp(
            locale: const Locale('en'),
            scrollBehavior: CustomScrollBehavior(),
            localizationsDelegates: const [
              L10n.delegate,
              GlobalMaterialLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
            ],
            supportedLocales: L10n.supportedLocales,
            theme: TwakeThemes.buildTheme(
              context,
              Brightness.light,
              primaryColor,
            ),
            home: Scaffold(
              body: Align(
                alignment: Alignment.topLeft,
                child: album == null
                    ? bubble
                    : MediaAlbumScope<Event>(
                        members: album,
                        idOf: mediaAlbumEventId,
                        child: bubble,
                      ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
  }

  final label = find.text('Forwarded message');

  testWidgets('a forwarded text says so, above the text', (tester) async {
    await pumpBubble(tester, message({...text, ...mark}));

    expect(label, findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(ForwardedLabel),
        matching: find.byIcon(Icons.shortcut),
      ),
      findsOneWidget,
    );
    expect(
      tester.getBottomLeft(label).dy,
      lessThanOrEqualTo(
        tester.getTopLeft(find.text('ok', findRichText: true)).dy,
      ),
    );
  });

  testWidgets('the time of a short forwarded text stays at the end of the '
      'bubble', (tester) async {
    await pumpBubble(tester, message({...text, ...mark}));

    expect(
      tester.getRect(find.byType(MessageTime).last).right,
      greaterThanOrEqualTo(tester.getRect(find.byType(ForwardedLabel)).right),
    );
  });

  testWidgets('a text its sender wrote says nothing', (tester) async {
    await pumpBubble(tester, message(text));

    expect(label, findsNothing);
  });

  testWidgets('a deleted forward says nothing', (tester) async {
    await pumpBubble(
      tester,
      message(
        {...text, ...mark},
        unsigned: {
          'redacted_because': {
            'type': EventTypes.Redaction,
            'content': <String, Object?>{},
            'event_id': r'$r',
            'sender': '@alice:example.org',
            'origin_server_ts': 0,
          },
        },
      ),
    );

    expect(label, findsNothing);
  });

  testWidgets('an edited forward still says so', (tester) async {
    final edit = message({
      'msgtype': MessageTypes.Text,
      'body': '* changed',
      'm.new_content': {'msgtype': MessageTypes.Text, 'body': 'changed'},
      'm.relates_to': {'rel_type': 'm.replace', 'event_id': r'$m'},
    }, id: r'$edit');

    await pumpBubble(tester, message({...text, ...mark}), others: [edit]);

    expect(find.text('changed', findRichText: true), findsOneWidget);
    expect(label, findsOneWidget);
  });

  testWidgets('a forward says so on a thread root and in a thread', (
    tester,
  ) async {
    await pumpBubble(
      tester,
      message({...text, ...mark}),
      threadCard: const Text('2 replies'),
    );
    expect(label, findsOneWidget);

    await pumpBubble(tester, message({...text, ...mark}), inThread: true);
    expect(label, findsOneWidget);
  });

  testWidgets('a screen reader hears that the message is forwarded', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();

    await pumpBubble(
      tester,
      message({...text, ...mark}, sender: '@bob:example.org'),
    );

    expect(find.bySemanticsLabel(RegExp('Forwarded message')), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('the mark of an image with no caption lines up with the mark of '
      'a text, in the media bubble', (tester) async {
    double inset() =>
        tester.getTopLeft(find.byType(ForwardedLabel)).dx -
        tester.getTopLeft(find.byType(MessageBubble)).dx;
    await pumpBubble(tester, message({...text, ...mark}));
    final textInset = inset();

    await pumpBubble(tester, message({...image, ...mark}));

    expect(inset(), textInset);
    expect(
      tester.widget<MessageBubble>(find.byType(MessageBubble)).contentType,
      BubbleContentType.mediaOnly,
    );
  });

  testWidgets('a forwarded album says it once', (tester) async {
    final first = message({...image, ...mark}, id: r'$a');
    final second = message({...image, ...mark}, id: r'$b');

    await pumpBubble(
      tester,
      first,
      others: [second],
      album: [first, second],
      width: 2000,
    );

    expect(label, findsOneWidget);
  });
}
