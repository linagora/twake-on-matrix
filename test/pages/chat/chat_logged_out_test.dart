import 'dart:async';
import 'dart:io' show File;

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart'
    show AsyncData, ProviderScope;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:just_audio/just_audio.dart';
import 'package:matrix/matrix.dart';
import 'package:matrix/src/models/timeline_chunk.dart';
import 'package:provider/provider.dart' show Provider;
import 'package:twake_chat/config/themes.dart';
import 'package:twake_chat/di/global/get_it_initializer.dart';
import 'package:twake_chat/domain/usecase/room/chat_get_pinned_events_interactor.dart';
import 'package:twake_chat/domain/usecase/room/delete_event_interactor.dart';
import 'package:twake_chat/domain/usecase/room/unblock_user_interactor.dart';
import 'package:twake_chat/pages/chat/chat_pinned_events/pinned_events_controller.dart';
import 'package:twake_chat/utils/manager/upload_manager/upload_manager.dart';
import 'package:twake_chat/utils/network_connection_service.dart';
import 'package:twake_chat/utils/search/search_engine.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/chat/chat.dart';
import 'package:twake_chat/domain/connection/entities/connection_loss.dart';
import 'package:twake_chat/providers/connection_loss_provider.dart';
import 'package:twake_chat/providers/active_matrix_client_provider.dart';
import 'package:twake_chat/pages/chat/events/audio_message/audio_player_widget.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';
import 'package:twake_chat/widgets/matrix.dart';
import 'package:visibility_detector/visibility_detector.dart';

import '../../fake_client.dart';

const _roomId = '!room:example.org';
const _me = '@alice:example.org';

class _Client extends Client {
  _Client()
    : super(
        'chat-logged-out-test',
        httpClient: FakeMatrixApi(),
        database: MockDatabase(),
      );

  late final _Room room = _Room(this);

  @override
  String? get userID => _me;

  bool loggedIn = true;

  @override
  String? get accessToken => loggedIn ? 'token' : null;

  @override
  Room? getRoomById(String id) => id == _roomId ? room : null;
}

/// A joined room whose timeline loads as each test tells it to.
class _Room extends Room {
  _Room(Client client) : super(id: _roomId, client: client);

  Future<Timeline> Function(Room room, void Function()? onUpdate) load =
      (room, onUpdate) async => _Timeline(room, onUpdate);

  @override
  Membership get membership => Membership.join;

  var typingCalls = 0;

  @override
  Future<void> setTyping(bool isTyping, {int? timeout}) async => typingCalls++;

  String unreadFrom = '';

  @override
  String get fullyRead => unreadFrom;

  @override
  Event? get lastEvent =>
      unreadFrom.isEmpty ? super.lastEvent : _message(this, r'$first', 'Hello');

  @override
  Future<Timeline> getTimeline({
    void Function(int index)? onChange,
    void Function(int index)? onRemove,
    void Function(int insertID)? onInsert,
    void Function()? onNewEvent,
    void Function()? onUpdate,
    String? eventContextId,
    int? limit = Room.defaultHistoryCount,
  }) => load(this, onUpdate);
}

/// A timeline whose server history request always fails, and counts them.
class _Timeline extends Timeline {
  _Timeline(Room room, void Function()? onUpdate, {List<Event>? events})
    : super(
        room: room,
        chunk: TimelineChunk(
          events:
              events ??
              [
                for (var i = 0; i < 25; i++)
                  _message(room, '\$m$i', 'Message $i'),
              ],
        ),
        onUpdate: onUpdate,
      );

  static int historyRequests = 0;
  static int futureRequests = 0;
  static Completer<void>? futureGate;

  @override
  bool get canRequestFuture => true;

  @override
  Future<void> requestFuture({
    int historyCount = Room.defaultHistoryCount,
    StateFilter? filter,
  }) async {
    futureRequests++;
    await futureGate?.future;
    throw Exception('offline');
  }

  @override
  bool get canRequestHistory => true;

  @override
  Future<void> requestHistory({
    int historyCount = Room.defaultHistoryCount,
    StateFilter? filter,
  }) async {
    historyRequests++;

    throw Exception('offline');
  }
}

Event _message(Room room, String id, String body) => Event(
  content: {'body': body, 'msgtype': MessageTypes.Text},
  type: EventTypes.Message,
  eventId: id,
  senderId: '@bob:example.org',
  originServerTs: DateTime(2026, 11, 23),
  room: room,
);

class _FakeMatrix extends Fake implements MatrixState {
  _FakeMatrix(this.client);

  @override
  final Client client;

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

Future<void> _pumpChat(WidgetTester tester, _Client client) async {
  final router = GoRouter(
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
      overrides: [
        activeMatrixClientProvider.overrideWithValue(client),
        connectionLossProvider.overrideWithValue(
          const AsyncData(ConnectionLoss.none),
        ),
      ],
      child: Provider<MatrixState>.value(
        value: _FakeMatrix(client),
        child: Builder(
          builder: (context) => MaterialApp.router(
            routerConfig: router,
            theme: TwakeThemes.buildTheme(context, Brightness.light),
            localizationsDelegates: L10n.localizationsDelegates,
            supportedLocales: L10n.supportedLocales,
          ),
        ),
      ),
    ),
  );
  await tester.pump();
  await tester.pump();
}

void main() {
  late _Client client;

  setUp(() {
    VisibilityDetectorController.instance.updateInterval = Duration.zero;
    getIt
      ..registerSingleton(ResponsiveUtils())
      ..registerSingleton(NetworkConnectionService(_OnlineConnectivity()))
      ..registerFactory(ChatGetPinnedEventsInteractor.new)
      ..registerFactory(PinnedEventsController.new)
      ..registerFactory(DeleteEventInteractor.new)
      ..registerFactory(UnblockUserInteractor.new)
      ..registerSingleton<UploadManager>(_NoUploads())
      ..registerSingleton(const SearchEngine());
    client = _Client();
    _Timeline.historyRequests = 0;
    _Timeline.futureRequests = 0;
    _Timeline.futureGate = null;
  });

  tearDown(() async {
    await getIt.reset();
  });

  Future<ChatController> openLoggedOutChat(WidgetTester tester) async {
    tester.view.physicalSize = const Size(400, 600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await _pumpChat(tester, client);
    await tester.pump(const Duration(seconds: 1));
    client.loggedIn = false;
    _Timeline.historyRequests = 0;
    client.room.typingCalls = 0;
    return tester.state<ChatController>(find.byType(Chat));
  }

  testWidgets('typing in a chat whose client is logged out sends no typing '
      'notice and raises no error', (tester) async {
    final controller = await openLoggedOutChat(tester);

    controller.onInputBarChanged('hello');
    await tester.pump(const Duration(seconds: 31));

    expect(client.room.typingCalls, 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets('asking for older messages on a logged-out client sends no '
      'request and raises no error', (tester) async {
    final controller = await openLoggedOutChat(tester);

    await controller.requestHistory();
    await tester.pump();

    expect(_Timeline.historyRequests, 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets('asking for newer messages on a logged-out client sends no '
      'request and raises no error', (tester) async {
    final controller = await openLoggedOutChat(tester);

    controller.requestFuture();
    await tester.pump();

    expect(_Timeline.futureRequests, 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a newer-messages request that fails after the chat is closed '
      'shows no error message and leaves no framework error', (tester) async {
    await _pumpChat(tester, client);
    await tester.pump(const Duration(seconds: 1));
    final controller = tester.state<ChatController>(find.byType(Chat));
    final gate = _Timeline.futureGate = Completer<void>();
    final escaped = <Object>[];
    runZonedGuarded(controller.requestFuture, (e, _) => escaped.add(e));
    // Closing the chat while the request is in flight.
    await tester.pumpWidget(const MaterialApp(home: SizedBox()));
    gate.complete();
    await tester.pump(const Duration(seconds: 1));

    expect(find.byType(SnackBar), findsNothing);
    // Only the request's own failure may escape, not a dead-context error.
    expect(escaped.whereType<FlutterError>(), isEmpty);
    expect(tester.takeException(), isNull);
  });
}
