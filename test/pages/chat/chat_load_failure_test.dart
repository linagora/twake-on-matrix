import 'dart:async';
import 'dart:io' show File;

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderScope;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:just_audio/just_audio.dart';
import 'package:linagora_design_flutter/buttons/linagora_button.dart';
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
import 'package:twake_chat/pages/chat/chat_loading_view.dart';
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
        'chat-load-failure-test',
        httpClient: FakeMatrixApi(),
        database: MockDatabase(),
      );

  late final _Room room = _Room(this);

  @override
  String? get userID => _me;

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

/// One cached message; older ones come from [history], from the server.
class _Timeline extends Timeline {
  _Timeline(
    Room room,
    void Function()? onUpdate, {
    this.history,
    bool cached = true,
  }) : super(
         room: room,
         chunk: TimelineChunk(
           events: [if (cached) _message(room, r'$first', 'Hello')],
         ),
         onUpdate: onUpdate,
       );

  final Future<void>? history;

  @override
  bool get canRequestHistory => history != null;

  @override
  Future<void> requestHistory({
    int historyCount = Room.defaultHistoryCount,
    StateFilter? filter,
  }) async => history;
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
  });

  tearDown(() async {
    await getIt.reset();
  });

  Future<void> openChat(WidgetTester tester) async {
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
        overrides: [activeMatrixClientProvider.overrideWithValue(client)],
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

  Future<void> closeChat(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 2));
  }

  L10n l10n(WidgetTester tester) => L10n.of(tester.element(find.byType(Chat)))!;

  Finder retryButton(WidgetTester tester) =>
      find.widgetWithText(LinagoraButton, l10n(tester).retry);

  testWidgets('a room that cannot load says a connection is needed and offers '
      'Retry', (tester) async {
    client.room.load = (_, _) => Future.error(Exception('database closed'));

    await openChat(tester);

    expect(find.byType(ChatLoadingView), findsNothing);
    expect(find.text(l10n(tester).chatNeedsConnection), findsOneWidget);
    expect(retryButton(tester), findsOneWidget);
    await closeChat(tester);
  });

  testWidgets('Retry loads the room again', (tester) async {
    client.room.load = (_, _) => Future.error(Exception('database closed'));
    await openChat(tester);
    client.room.load = (room, onUpdate) async => _Timeline(room, onUpdate);

    await tester.tap(retryButton(tester));
    await tester.pump();
    await tester.pump();

    expect(retryButton(tester), findsNothing);
    expect(find.text('Hello'), findsOneWidget);
    await closeChat(tester);
  });

  testWidgets('a room still loading after 30 s keeps its cached messages '
      'under a Retry banner', (tester) async {
    final history = Completer<void>();
    client.room.load = (room, onUpdate) async =>
        _Timeline(room, onUpdate, history: history.future);
    await openChat(tester);

    await tester.pump(const Duration(seconds: 29));
    expect(find.byType(ChatLoadingView), findsOneWidget);
    expect(retryButton(tester), findsNothing);

    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
    expect(find.byType(ChatLoadingView), findsNothing);
    expect(find.text('Hello'), findsOneWidget);
    expect(find.text(l10n(tester).chatCouldNotBeRefreshed), findsOneWidget);
    expect(retryButton(tester), findsOneWidget);
    expect(find.text(l10n(tester).chatNeedsConnection), findsNothing);

    history.complete();
    await tester.pump();
    await tester.pump();
    expect(find.text(l10n(tester).chatCouldNotBeRefreshed), findsNothing);
    await closeChat(tester);
  });

  testWidgets('a room with nothing cached still loading after 30 s shows the '
      'failure view', (tester) async {
    final history = Completer<void>();
    client.room.load = (room, onUpdate) async =>
        _Timeline(room, onUpdate, history: history.future, cached: false);
    await openChat(tester);

    await tester.pump(const Duration(seconds: 30));

    expect(find.byType(ChatLoadingView), findsNothing);
    expect(find.text(l10n(tester).chatNeedsConnection), findsOneWidget);
    expect(find.text(l10n(tester).chatCouldNotBeRefreshed), findsNothing);
    expect(retryButton(tester), findsOneWidget);

    history.complete();
    await closeChat(tester);
  });

  testWidgets('after Retry, the first load finishing late is dropped', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final firstHistory = Completer<void>();
    client.room.load = (room, onUpdate) async =>
        _Timeline(room, onUpdate, history: firstHistory.future);
    await openChat(tester);
    await tester.pump(const Duration(seconds: 30));
    final retryHistory = Completer<void>();
    client.room.load = (room, onUpdate) async =>
        _Timeline(room, onUpdate, history: retryHistory.future);
    await tester.tap(retryButton(tester));
    await tester.pump();

    firstHistory.complete();
    await tester.pump();
    await tester.pump();
    expect(find.byType(ChatLoadingView), findsOneWidget);

    retryHistory.complete();
    await tester.pump();
    await tester.pump();
    expect(find.byType(ChatLoadingView), findsNothing);
    expect(find.text('Hello'), findsOneWidget);
    await closeChat(tester);
  });

  testWidgets('a room that loads in time shows no Retry', (tester) async {
    await openChat(tester);

    await tester.pump(const Duration(seconds: 31));

    expect(find.text('Hello'), findsOneWidget);
    expect(retryButton(tester), findsNothing);
    await closeChat(tester);
  });
}
