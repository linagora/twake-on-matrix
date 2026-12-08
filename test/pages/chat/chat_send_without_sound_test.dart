import 'dart:io' show File;

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderScope;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:just_audio/just_audio.dart';
import 'package:matrix/matrix.dart';
import 'package:matrix/src/models/timeline_chunk.dart';
import 'package:provider/provider.dart' show Provider;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:twake_chat/config/app_config.dart';
import 'package:twake_chat/config/themes.dart';
import 'package:twake_chat/di/global/get_it_initializer.dart';
import 'package:twake_chat/domain/usecase/room/chat_get_pinned_events_interactor.dart';
import 'package:twake_chat/domain/usecase/room/delete_event_interactor.dart';
import 'package:twake_chat/domain/usecase/room/report_content_interactor.dart';
import 'package:twake_chat/domain/usecase/room/unblock_user_interactor.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/chat/chat.dart';
import 'package:twake_chat/pages/chat/chat_input_row_send_btn.dart';
import 'package:twake_chat/pages/chat/chat_pinned_events/pinned_events_controller.dart';
import 'package:twake_chat/pages/chat/events/audio_message/audio_player_widget.dart';
import 'package:twake_chat/pages/chat/send_menu_action.dart';
import 'package:twake_chat/presentation/mixins/audio_mixin.dart';
import 'package:twake_chat/providers/active_matrix_client_provider.dart';
import 'package:twake_chat/utils/manager/upload_manager/upload_manager.dart';
import 'package:twake_chat/utils/network_connection_service.dart';
import 'package:twake_chat/utils/platform_infos.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';
import 'package:twake_chat/utils/search/search_engine.dart';
import 'package:twake_chat/widgets/context_menu/twake_context_menu.dart';
import 'package:twake_chat/widgets/matrix.dart';
import 'package:twake_chat/widgets/twake_app.dart';
import 'package:visibility_detector/visibility_detector.dart';

import '../../lenient_database.dart';

const _roomId = '!room:example.org';
const _me = '@alice:example.org';
const _label = 'Send without sound';

class _Client extends Client {
  _Client()
    : super(
        'chat-send-without-sound-test',
        httpClient: FakeMatrixApi(),
        database: LenientDatabase(),
      );

  late final _Room room = _Room(this);

  @override
  String? get userID => _me;

  @override
  Room? getRoomById(String id) => id == _roomId ? room : null;
}

class _Room extends Room {
  _Room(Client client)
    : super(id: _roomId, client: client, membership: Membership.join);

  final sentTexts = <String>[];

  final sentContents = <Map<String, dynamic>>[];

  @override
  Future<void> setTyping(bool isTyping, {int? timeout}) async {}

  @override
  Future<String?> sendTextEvent(
    String message, {
    String? txid,
    Event? inReplyTo,
    String? editEventId,
    bool parseMarkdown = true,
    bool parseCommands = true,
    String msgtype = MessageTypes.Text,
    String? threadRootEventId,
    String? threadLastEventId,
    StringBuffer? commandStdout,
    bool addMentions = true,
    bool displayPendingEvent = true,
  }) async {
    sentTexts.add(message);
    return r'$text';
  }

  @override
  Future<String?> sendEvent(
    Map<String, dynamic> content, {
    String type = EventTypes.Message,
    String? txid,
    Event? inReplyTo,
    String? editEventId,
    String? threadRootEventId,
    String? threadLastEventId,
    bool displayPendingEvent = true,
  }) async {
    sentContents.add(content);
    return r'$content';
  }

  late final messages = [_message(this, r'$first', 'Hello')];

  @override
  Future<Timeline> getTimeline({
    void Function(int index)? onChange,
    void Function(int index)? onRemove,
    void Function(int insertID)? onInsert,
    void Function()? onNewEvent,
    void Function()? onUpdate,
    String? eventContextId,
    int? limit = Room.defaultHistoryCount,
  }) async => Timeline(
    room: this,
    chunk: TimelineChunk(events: messages),
    onChange: onChange,
    onRemove: onRemove,
    onInsert: onInsert,
    onNewEvent: onNewEvent,
    onUpdate: onUpdate,
  );
}

Event _message(
  Room room,
  String id,
  String body, {
  Map<String, Object?> relation = const {},
}) => Event(
  content: {'body': body, 'msgtype': MessageTypes.Text, ...relation},
  type: EventTypes.Message,
  eventId: id,
  senderId: '@bob:example.org',
  originServerTs: DateTime(2026, 11, 27),
  room: room,
);

class _FakeMatrix extends Fake implements MatrixState {
  _FakeMatrix(this.client);

  @override
  final Client client;

  @override
  List<Client> get currentClients => [client];

  @override
  String? supportChatRoomId;

  @override
  File? wallpaper;

  @override
  AudioPlayer audioPlayer = _SilentPlayer();

  @override
  final voiceMessageEvent = ValueNotifier<Event?>(null);

  @override
  final currentAudioStatus = ValueNotifier(AudioPlayerStatus.notDownloaded);

  @override
  String toString({DiagnosticLevel minLevel = DiagnosticLevel.info}) =>
      '_FakeMatrix';
}

class _NoUploads implements UploadManager {
  @override
  Future<void> failInterruptedUploads(Iterable<Event> events) async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class _SilentPlayer extends Fake implements AudioPlayer {
  @override
  bool get playing => false;

  @override
  Future<void> stop() async {}

  @override
  Future<void> clearAudioSources() async {}
}

class _OnlineConnectivity extends Fake implements Connectivity {
  @override
  Stream<List<ConnectivityResult>> get onConnectivityChanged =>
      const Stream.empty();

  @override
  Future<List<ConnectivityResult>> checkConnectivity() async => const [
    ConnectivityResult.wifi,
  ];
}

void main() {
  late _Client client;
  late _Room room;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    VisibilityDetectorController.instance.updateInterval = Duration.zero;
    final threadsEnabled = AppConfig.threadsEnabled;
    AppConfig.threadsEnabled = true;
    PlatformInfos.isTestingForIOS = true;
    WidgetController.hitTestWarningShouldBeFatal = true;
    addTearDown(() {
      WidgetController.hitTestWarningShouldBeFatal = false;
      AppConfig.threadsEnabled = threadsEnabled;
      PlatformInfos.isTestingForIOS = false;
    });
    getIt
      ..registerSingleton(ResponsiveUtils())
      ..registerSingleton(NetworkConnectionService(_OnlineConnectivity()))
      ..registerFactory(ChatGetPinnedEventsInteractor.new)
      ..registerFactory(PinnedEventsController.new)
      ..registerFactory(DeleteEventInteractor.new)
      ..registerFactory(UnblockUserInteractor.new)
      ..registerFactory(ReportContentInteractor.new)
      ..registerSingleton<UploadManager>(_NoUploads())
      ..registerSingleton(const SearchEngine());
    client = _Client();
    room = client.room;
  });

  tearDown(() async {
    await getIt.reset();
  });

  Future<void> openChat(WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final router = GoRouter(
      navigatorKey: TwakeApp.routerKey = GlobalKey<NavigatorState>(),
      routes: [
        GoRoute(
          path: '/',
          builder: (_, _) => const Chat(roomId: _roomId),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [activeMatrixClientProvider.overrideWithValue(client)],
        child: Provider<MatrixState>.value(
          value: _FakeMatrix(client),
          child: Builder(
            builder: (context) => MaterialApp.router(
              routerConfig: router,
              locale: const Locale('en'),
              theme: TwakeThemes.buildTheme(context, Brightness.light),
              localizationsDelegates: L10n.localizationsDelegates,
              supportedLocales: L10n.supportedLocales,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    ScaffoldMessenger.of(tester.element(find.byType(Chat))).clearSnackBars();
    await tester.pumpAndSettle();
  }

  ChatController chat(WidgetTester tester) =>
      tester.state<ChatController>(find.byType(Chat));

  final sendButton = find.descendant(
    of: find.byType(ChatInputRowSendBtn),
    matching: find.byType(InkWell),
  );

  Future<void> type(WidgetTester tester, String text) async {
    await tester.enterText(find.byType(TextField), text);
    await tester.pump();
  }

  Future<void> longPressSend(WidgetTester tester) async {
    await tester.longPress(sendButton);
    await tester.pumpAndSettle();
  }

  Future<void> settleSend(WidgetTester tester) async {
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
  }

  Future<void> leaveTheApp(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 31));
  }

  testWidgets('a long press on Send offers to send without sound, which sends '
      'the same text with the silent key', (tester) async {
    await openChat(tester);
    await type(tester, 'hello');

    await longPressSend(tester);
    await tester.tap(find.text(_label));
    await settleSend(tester);

    expect(room.sentContents, [
      {
        'app.twake.chat.silent': true,
        'msgtype': MessageTypes.Text,
        'body': 'hello',
      },
    ]);
    expect(room.sentTexts, isEmpty);
    expect(chat(tester).sendController.text, isEmpty);
    await leaveTheApp(tester);
  });

  testWidgets('a tap on Send sends without the silent key', (tester) async {
    await openChat(tester);
    await type(tester, 'hello');

    await tester.tap(sendButton);
    await settleSend(tester);

    expect(room.sentTexts, ['hello']);
    expect(room.sentContents, isEmpty);
    await leaveTheApp(tester);
  });

  testWidgets('closing the menu sends nothing and keeps the text', (
    tester,
  ) async {
    await openChat(tester);
    await type(tester, 'hello');
    await longPressSend(tester);

    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();

    expect(find.text(_label), findsNothing);
    expect(room.sentTexts, isEmpty);
    expect(room.sentContents, isEmpty);
    expect(chat(tester).sendController.text, 'hello');
    await leaveTheApp(tester);
  });

  testWidgets('it is not offered while editing a message', (tester) async {
    await openChat(tester);
    chat(tester).editEventNotifier.value = room.messages.first;
    await type(tester, 'hello');

    await longPressSend(tester);

    expect(find.text(_label), findsNothing);
    expect(find.byType(TwakeContextMenu), findsNothing);
    await leaveTheApp(tester);
  });

  testWidgets('it is not offered for a reply to a message of a thread', (
    tester,
  ) async {
    await openChat(tester);
    chat(tester).replyEventNotifier.value = _message(
      room,
      r'$inThread',
      'in a thread',
      relation: const {
        'm.relates_to': {
          'rel_type': RelationshipTypes.thread,
          'event_id': r'$first',
        },
      },
    );
    await type(tester, 'hello');

    await longPressSend(tester);

    expect(find.text(_label), findsNothing);
    await leaveTheApp(tester);
  });

  testWidgets('it is offered for a reply to a message of the room', (
    tester,
  ) async {
    await openChat(tester);
    chat(tester).replyEventNotifier.value = room.messages.first;
    await type(tester, 'hello');

    await longPressSend(tester);

    expect(find.text(_label), findsOneWidget);
    await leaveTheApp(tester);
  });

  testWidgets('it is not offered for a command, which cannot carry the key', (
    tester,
  ) async {
    await openChat(tester);
    await type(tester, '/me waves');

    await longPressSend(tester);

    expect(find.text(_label), findsNothing);
    await leaveTheApp(tester);
  });

  testWidgets('it is not offered outside Android and iOS', (tester) async {
    PlatformInfos.isTestingForIOS = false;
    await openChat(tester);
    await type(tester, 'hello');

    await longPressSend(tester);

    expect(find.text(_label), findsNothing);
    await leaveTheApp(tester);
  });

  testWidgets('an action picked after the Send button is gone does nothing', (
    tester,
  ) async {
    final inputText = ValueNotifier('hello');
    final picked = <SendMenuAction>[];
    await tester.pumpWidget(
      Builder(
        builder: (context) => MaterialApp(
          locale: const Locale('en'),
          theme: TwakeThemes.buildTheme(context, Brightness.light),
          localizationsDelegates: L10n.localizationsDelegates,
          supportedLocales: L10n.supportedLocales,
          home: Scaffold(
            body: Center(
              child: ChatInputRowSendBtn(
                inputText: inputText,
                onTap: () {},
                menuActions: () => SendMenuAction.values,
                onMenuAction: picked.add,
                audioRecordStateNotifier: ValueNotifier(
                  AudioRecordState.initial,
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await longPressSend(tester);

    inputText.value = '';
    await tester.pump();
    await tester.tap(find.text(_label));
    await tester.pumpAndSettle();

    expect(picked, isEmpty);
  });
}
