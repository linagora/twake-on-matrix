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
import 'package:twake_chat/domain/assistant_consent/entities/assistant_consent.dart';
import 'package:twake_chat/domain/connection/entities/connection_loss.dart';
import 'package:twake_chat/domain/usecase/room/chat_get_pinned_events_interactor.dart';
import 'package:twake_chat/domain/usecase/room/delete_event_interactor.dart';
import 'package:twake_chat/domain/usecase/room/unblock_user_interactor.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/chat/assistant_request/providers/waiting_assistant_request_provider.dart';
import 'package:twake_chat/pages/chat/assistant_request/widgets/assistant_request_card.dart';
import 'package:twake_chat/pages/chat/chat.dart';
import 'package:twake_chat/pages/chat/chat_pinned_events/pinned_events_controller.dart';
import 'package:twake_chat/pages/chat/events/audio_message/audio_player_widget.dart';
import 'package:twake_chat/providers/active_matrix_client_provider.dart';
import 'package:twake_chat/providers/connection_loss_provider.dart';
import 'package:twake_chat/utils/manager/upload_manager/upload_manager.dart';
import 'package:twake_chat/utils/network_connection_service.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';
import 'package:twake_chat/utils/search/search_engine.dart';
import 'package:twake_chat/widgets/matrix.dart';
import 'package:visibility_detector/visibility_detector.dart';

import '../../fake_client.dart';

const _roomId = '!room:example.org';
const _me = '@alice:example.org';
const _asker = '@bob:example.org';
final _waiting = AssistantRequest(
  assistantId: '@hermes_bob:example.org',
  requesterId: _asker,
  at: DateTime(2026, 12, 15),
);

class _Client extends Client {
  _Client({this.myId = _me, this.hasRoom = true})
    : super(
        'chat-view-body-assistant-request-test',
        httpClient: FakeMatrixApi(),
        database: MockDatabase(),
      );

  final String? myId;
  final bool hasRoom;

  late final _Room room = _Room(this);

  @override
  String? get userID => myId;

  @override
  Room? getRoomById(String id) => hasRoom && id == _roomId ? room : null;
}

class _Room extends Room {
  _Room(Client client) : super(id: _roomId, client: client);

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
  }) async => Timeline(
    room: this,
    chunk: TimelineChunk(
      events: [
        Event(
          content: {'body': 'Hello', 'msgtype': MessageTypes.Text},
          type: EventTypes.Message,
          eventId: r'$hello',
          senderId: _asker,
          originServerTs: DateTime(2026, 12, 15),
          room: this,
        ),
      ],
    ),
    onUpdate: onUpdate,
  );
}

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

Future<void> _pumpChat(
  WidgetTester tester,
  _Client client, {
  required AssistantRequest? waiting,
}) async {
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
      retry: (_, _) => null,
      overrides: [
        activeMatrixClientProvider.overrideWithValue(client),
        connectionLossProvider.overrideWithValue(
          const AsyncData(ConnectionLoss.none),
        ),
        waitingAssistantRequestProvider(
          userId: _me,
          roomId: _roomId,
        ).overrideWith((ref) => Stream.value(waiting)),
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
  await tester.pump(const Duration(seconds: 1));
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

  testWidgets('the chat shows the card of a request waiting for me', (
    tester,
  ) async {
    await _pumpChat(
      tester,
      client,
      waiting: AssistantRequest(
        assistantId: '@hermes_bob:example.org',
        requesterId: _asker,
        at: DateTime(2026, 12, 15),
      ),
    );

    expect(
      find.descendant(
        of: find.byType(AssistantRequestCard),
        matching: find.byKey(const ValueKey('assistant_request_card')),
      ),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('the chat shows no card when no request waits for me', (
    tester,
  ) async {
    await _pumpChat(tester, client, waiting: null);

    expect(find.byKey(const ValueKey('assistant_request_card')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the chat of a client without a user id shows no card', (
    tester,
  ) async {
    await _pumpChat(tester, _Client(myId: null), waiting: _waiting);

    expect(find.byType(AssistantRequestCard), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the chat of a room the client does not hold shows no card', (
    tester,
  ) async {
    await _pumpChat(tester, _Client(hasRoom: false), waiting: _waiting);

    expect(find.byType(AssistantRequestCard), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
