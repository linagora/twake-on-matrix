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
import 'package:provider/provider.dart' show Provider;
import 'package:twake_chat/config/themes.dart';
import 'package:twake_chat/data/archived_rooms/datasources_impl/archived_rooms_datasource_impl.dart';
import 'package:twake_chat/data/archived_rooms/sources/archived_rooms_keeper.dart';
import 'package:twake_chat/data/archived_rooms/sources/archived_rooms_sessions.dart';
import 'package:twake_chat/di/global/get_it_initializer.dart';
import 'package:twake_chat/domain/connection/entities/connection_loss.dart';
import 'package:twake_chat/domain/usecase/room/chat_get_pinned_events_interactor.dart';
import 'package:twake_chat/domain/usecase/room/delete_event_interactor.dart';
import 'package:twake_chat/domain/usecase/room/unblock_user_interactor.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/chat/chat.dart';
import 'package:twake_chat/pages/chat/chat_pinned_events/pinned_events_controller.dart';
import 'package:twake_chat/pages/chat/events/audio_message/audio_player_widget.dart';
import 'package:twake_chat/providers/active_matrix_client_provider.dart';
import 'package:twake_chat/providers/archived_rooms_keeper_provider.dart';
import 'package:twake_chat/providers/connection_loss_provider.dart';
import 'package:twake_chat/utils/manager/upload_manager/upload_manager.dart';
import 'package:twake_chat/utils/network_connection_service.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';
import 'package:twake_chat/utils/search/search_engine.dart';
import 'package:twake_chat/widgets/matrix.dart';
import 'package:twake_chat/widgets/twake_app.dart';
import 'package:visibility_detector/visibility_detector.dart';

import '../../fake_client.dart';
import '../../fixtures/fake_retry_time.dart';

const _roomId = '!room:example.org';
const _archivePage = Key('archive');

class _Client extends Client {
  _Client()
    : super(
        'chat-forget-room-test',
        httpClient: FakeMatrixApi(),
        database: MockDatabase(),
      );

  late final _Room room = _Room(this);

  @override
  String? get userID => '@alice:example.org';

  @override
  Room? getRoomById(String id) => id == _roomId ? room : null;
}

class _Room extends Room {
  _Room(Client client) : super(id: _roomId, client: client);

  @override
  Membership get membership => Membership.leave;
}

class _Keeper extends ArchivedRoomsKeeper {
  _Keeper()
    : super(
        (client) => ArchivedRoomsDatasourceImpl(
          client,
          ArchivedRoomsSessions(),
          FakeRetryTime().retry,
        ),
      );

  final List<String> forgotten = [];
  Future<void>? gate;
  Exception? refusal;

  @override
  Future<void> forgetAndDrop(Room room) async {
    await gate;
    final refused = refusal;
    if (refused != null) throw refused;
    forgotten.add(room.id);
  }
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

class _Harness {
  void prepare() {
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
  }

  Future<void> cleanUp() async {
    await getIt.reset();
  }

  Future<_Keeper> openChat(WidgetTester tester) async {
    final client = _Client();
    final keeper = _Keeper();
    TwakeApp.routerKey = GlobalKey<NavigatorState>();
    final router = GoRouter(
      navigatorKey: TwakeApp.routerKey,
      routes: [
        GoRoute(
          path: '/',
          builder: (_, _) => const Chat(roomId: _roomId),
        ),
        GoRoute(
          path: '/rooms/archive',
          builder: (_, _) => const SizedBox(key: _archivePage),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          activeMatrixClientProvider.overrideWithValue(client),
          archivedRoomsKeeperProvider.overrideWithValue(keeper),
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
    return keeper;
  }

  Future<void> deletingAnArchivedChatForgetsItThrough(
    WidgetTester tester,
  ) async {
    final keeper = await openChat(tester);

    tester.state<ChatController>(find.byType(Chat)).forgetRoom();
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 5));

    expect(keeper.forgotten, [_roomId]);
    expect(find.byKey(_archivePage), findsOneWidget);
  }

  Future<void> aDeleteRefusedByTheServerStaysOnTheChat(
    WidgetTester tester,
  ) async {
    final keeper = await openChat(tester);
    keeper.refusal = Exception('refused');

    tester.state<ChatController>(find.byType(Chat)).forgetRoom();
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.text('Close'));
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 5));

    expect(keeper.forgotten, isEmpty);
    expect(find.byKey(_archivePage), findsNothing);
    expect(find.byType(Chat), findsOneWidget);
  }

  Future<void> aChatClosedWhileItIsDeleted(WidgetTester tester) async {
    final keeper = await openChat(tester);
    final forgetting = Completer<void>();
    keeper.gate = forgetting.future;

    tester.state<ChatController>(find.byType(Chat)).forgetRoom();
    await tester.pump();
    await tester.pumpWidget(const SizedBox());
    forgetting.complete();
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 5));

    expect(keeper.forgotten, [_roomId]);
  }
}

void main() {
  final harness = _Harness();
  setUp(harness.prepare);
  tearDown(harness.cleanUp);
  testWidgets(
    'deleting an archived chat forgets it through the keeper',
    harness.deletingAnArchivedChatForgetsItThrough,
  );
  testWidgets(
    'a delete refused by the server stays on the chat',
    harness.aDeleteRefusedByTheServerStaysOnTheChat,
  );
  testWidgets(
    'a chat closed while it is deleted finishes quietly',
    harness.aChatClosedWhileItIsDeleted,
  );
}
