import 'dart:io' show File;

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderScope;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:just_audio/just_audio.dart';
import 'package:matrix/matrix.dart';
// ignore: implementation_imports
import 'package:matrix/src/models/timeline_chunk.dart';
import 'package:provider/provider.dart' show Provider;
import 'package:twake_chat/data/connection/datasources_impl/connection_datasource_impl.provider.dart';
import 'package:twake_chat/config/themes.dart';
import 'package:twake_chat/di/global/get_it_initializer.dart';
import 'package:twake_chat/domain/model/thread/thread_ref.dart';
import 'package:twake_chat/domain/model/thread/thread_unread.dart';
import 'package:twake_chat/domain/usecase/room/chat_get_pinned_events_interactor.dart';
import 'package:twake_chat/domain/usecase/room/delete_event_interactor.dart';
import 'package:twake_chat/domain/usecase/room/unblock_user_interactor.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/chat/chat.dart';
import 'package:twake_chat/pages/chat/chat_pinned_events/pinned_events_controller.dart';
import 'package:twake_chat/pages/chat/events/audio_message/audio_player_widget.dart';
import 'package:twake_chat/pages/chat/thread/unread_thread_banner.dart';
import 'package:twake_chat/providers/active_matrix_client_provider.dart';
import 'package:twake_chat/utils/manager/upload_manager/upload_manager.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';
import 'package:twake_chat/utils/search/search_engine.dart';
import 'package:twake_chat/utils/every_message_badge/every_message_counts.dart';
import 'package:twake_chat/utils/thread_unread/thread_unread_access.dart';
import 'package:twake_chat/utils/thread_unread/thread_unread_store.dart';
import 'package:twake_chat/utils/thread_unread/thread_unread_store.provider.dart';
import 'package:twake_chat/widgets/matrix.dart';
import 'package:visibility_detector/visibility_detector.dart';

import '../../../fake_client.dart';

const _roomId = '!room:example.org';

const _unreadThread = ThreadUnread(
  rootEventId: r'$root',
  notificationCount: 2,
  highlightCount: 0,
  followed: true,
);

class _Client extends Client implements ThreadUnreadStoreOwner {
  _Client()
    : super(
        'chat-unread-thread-banner-test',
        httpClient: FakeMatrixApi(),
        database: MockDatabase(),
      );

  late final _Room room = _Room(this);

  @override
  late final _StoredCounts threadUnread = _StoredCounts(this);

  @override
  String? get userID => '@alice:example.org';

  @override
  Room? getRoomById(String id) => id == _roomId ? room : null;
}

class _StoredCounts extends ThreadUnreadStore {
  _StoredCounts(Client client)
    : _mainCounts = _MainCounts(client),
      super(client: client);

  final _MainCounts _mainCounts;

  @override
  _MainCounts get everyMessage => _mainCounts;
}

class _MainCounts extends EveryMessageCounts {
  _MainCounts(Client client) : super(client: client, onChanged: (_) {});

  int unread = 0;

  @override
  ThreadCounts mainNotifiedOf(Room room) =>
      (notificationCount: unread, highlightCount: 0);
}

class _Room extends Room {
  _Room(Client client) : super(id: _roomId, client: client);

  @override
  Future<void> setReadMarker(
    String? eventId, {
    String? mRead,
    bool? public,
  }) async {}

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
          eventId: r'$first',
          senderId: '@bob:example.org',
          originServerTs: DateTime(2026, 11, 23),
          room: this,
        ),
      ],
    ),
    onChange: onChange,
    onRemove: onRemove,
    onInsert: onInsert,
    onNewEvent: onNewEvent,
    onUpdate: onUpdate,
  );
}

class _Store extends ChangeNotifier implements ThreadUnreadAccess {
  _Store(this._threads);

  final List<ThreadUnread> _threads;

  @override
  List<ThreadUnread> threadsOf(Room room) => _threads;

  @override
  int unreadCount(ThreadRef thread) => 0;

  @override
  Listenable get resolvedChanges => this;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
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

void main() {
  late _Client client;
  late ValueNotifier<ThreadUnreadAccess?> given;

  setUp(() {
    VisibilityDetectorController.instance.updateInterval = Duration.zero;
    getIt
      ..registerSingleton(ResponsiveUtils())
      ..registerFactory(ChatGetPinnedEventsInteractor.new)
      ..registerFactory(PinnedEventsController.new)
      ..registerFactory(DeleteEventInteractor.new)
      ..registerFactory(UnblockUserInteractor.new)
      ..registerSingleton<UploadManager>(_NoUploads())
      ..registerSingleton(const SearchEngine());
    client = _Client();
    given = ValueNotifier(null);
  });

  tearDown(() async {
    given.dispose();
    await getIt.reset();
  });

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(seconds: 1));
    }
  }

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
        overrides: [
          connectivityProvider.overrideWithValue(_OnlineConnectivity()),
          activeMatrixClientProvider.overrideWithValue(client),
          threadUnreadStoreProvider.overrideWith((ref, _) {
            void changed() => ref.invalidateSelf();
            given.addListener(changed);
            ref.onDispose(() => given.removeListener(changed));
            return given.value;
          }),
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
    await settle(tester);
  }

  testWidgets('shows the banner for an unread thread of the store its '
      'provider gives', (tester) async {
    given.value = _Store([_unreadThread]);

    await openChat(tester);

    expect(find.byType(UnreadThreadBanner), findsOneWidget);
  });

  testWidgets('shows no banner while the main timeline has unread messages '
      'only the device counts', (tester) async {
    client.threadUnread.everyMessage.unread = 1;
    given.value = _Store([_unreadThread]);

    await openChat(tester);

    expect(find.byType(UnreadThreadBanner), findsNothing);
  });

  testWidgets('shows no banner when the store has no unread thread', (
    tester,
  ) async {
    given.value = _Store([]);

    await openChat(tester);

    expect(find.byType(UnreadThreadBanner), findsNothing);
  });

  testWidgets('shows the banner once the provider gives a store with an '
      'unread thread', (tester) async {
    await openChat(tester);
    expect(find.byType(UnreadThreadBanner), findsNothing);

    given.value = _Store([_unreadThread]);
    await settle(tester);

    expect(find.byType(UnreadThreadBanner), findsOneWidget);
  });

  testWidgets('hides the banner once the provider gives no store', (
    tester,
  ) async {
    given.value = _Store([_unreadThread]);
    await openChat(tester);

    given.value = null;
    await settle(tester);

    expect(find.byType(UnreadThreadBanner), findsNothing);
  });
}
