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
import 'package:twake_chat/config/themes.dart';
import 'package:twake_chat/di/global/get_it_initializer.dart';
import 'package:twake_chat/domain/model/thread/thread_ref.dart';
import 'package:twake_chat/domain/model/thread/thread_unread.dart';
import 'package:twake_chat/domain/usecase/room/chat_get_pinned_events_interactor.dart';
import 'package:twake_chat/domain/usecase/room/delete_event_interactor.dart';
import 'package:twake_chat/domain/usecase/room/unblock_user_interactor.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/chat/chat.dart';
import 'package:twake_chat/pages/chat/chat_event_list.dart';
import 'package:twake_chat/pages/chat/chat_input_row.dart';
import 'package:twake_chat/pages/chat/chat_pinned_events/pinned_events_controller.dart';
import 'package:twake_chat/pages/chat/chat_pinned_events/pinned_events_view.dart';
import 'package:twake_chat/pages/chat/events/audio_message/audio_player_widget.dart';
import 'package:twake_chat/pages/chat/thread/unread_thread_banner.dart';
import 'package:twake_chat/providers/active_matrix_client_provider.dart';
import 'package:twake_chat/utils/manager/upload_manager/upload_manager.dart';
import 'package:twake_chat/utils/network_connection_service.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';
import 'package:twake_chat/utils/search/search_engine.dart';
import 'package:twake_chat/utils/thread_unread/thread_unread_access.dart';
import 'package:twake_chat/utils/thread_unread/thread_unread_store.provider.dart';
import 'package:twake_chat/widgets/matrix.dart';
import 'package:twake_chat/widgets/twake_components/unread_count_badge.dart';
import 'package:visibility_detector/visibility_detector.dart';

import '../../fake_client.dart';

const _roomId = '!room:example.org';
const _bob = '@bob:example.org';
const _roomUpdates = 5;

const _unreadThread = ThreadUnread(
  rootEventId: r'$root',
  notificationCount: 2,
  highlightCount: 0,
  followed: true,
);

class _Client extends Client {
  _Client()
    : super(
        'chat-room-update-scope-test',
        httpClient: FakeMatrixApi(),
        database: MockDatabase(),
      );

  late final _Room room = _Room(this);

  @override
  String? get userID => '@alice:example.org';

  @override
  Room? getRoomById(String id) => id == _roomId ? room : null;
}

typedef _StateKey = ({String type, String stateKey});

class _Room extends Room {
  _Room(Client client) : super(id: _roomId, client: client);

  void update() => onUpdate.add(id);

  void rename(String name) =>
      _setRoomState((type: EventTypes.RoomName, stateKey: ''), {'name': name});

  void requireLevelToSend(int level) => _setRoomState(
    (type: EventTypes.RoomPowerLevels, stateKey: ''),
    {'events_default': level},
  );

  void setBobMembership(Membership membership) => _setRoomState(
    (type: EventTypes.RoomMember, stateKey: _bob),
    {'membership': membership.name},
  );

  void pin(List<String> eventIds) => _setRoomState(
    (type: EventTypes.RoomPinnedEvents, stateKey: ''),
    {'pinned': eventIds},
  );

  void _setRoomState(_StateKey key, Map<String, Object?> content) => setState(
    Event(
      content: content,
      type: key.type,
      eventId: '\$${key.type}-${key.stateKey}-${content.hashCode}',
      senderId: _bob,
      stateKey: key.stateKey,
      originServerTs: DateTime(2026, 12, 3),
      room: this,
    ),
  );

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
          senderId: _bob,
          originServerTs: DateTime(2026, 12, 3),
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

ChatEventList _eventList(WidgetTester tester) =>
    tester.widget<ChatEventList>(find.byType(ChatEventList));

ChatInputRow _composer(WidgetTester tester) =>
    tester.widget<ChatInputRow>(find.byType(ChatInputRow));

Finder _inAppBar(String text) =>
    find.descendant(of: find.byType(AppBar), matching: find.text(text));

void main() {
  late _Client client;
  late ThreadUnreadAccess? store;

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
    store = null;
  });

  tearDown(() async {
    await getIt.reset();
  });

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(seconds: 1));
    }
  }

  Future<void> updateRoom(WidgetTester tester) async {
    client.room.update();
    await tester.pump(const Duration(seconds: 1));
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
          activeMatrixClientProvider.overrideWithValue(client),
          threadUnreadStoreProvider.overrideWith((ref, _) => store),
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

  group('the timeline and the composer', () {
    testWidgets('are not rebuilt by room updates that move no receipt', (
      tester,
    ) async {
      await openChat(tester);
      final eventList = _eventList(tester);
      final composer = _composer(tester);

      for (var update = 1; update <= _roomUpdates; update++) {
        client.room.notificationCount = update;
        await updateRoom(tester);
      }

      expect(identical(_eventList(tester), eventList), isTrue);
      expect(identical(_composer(tester), composer), isTrue);
    });

    testWidgets('only the timeline is rebuilt when someone else reads on', (
      tester,
    ) async {
      await openChat(tester);
      final eventList = _eventList(tester);
      final composer = _composer(tester);

      client.room.receiptState.global.otherUsers[_bob] = LatestReceiptStateData(
        r'$first',
        1,
      );
      await updateRoom(tester);

      expect(identical(_eventList(tester), eventList), isFalse);
      expect(identical(_composer(tester), composer), isTrue);
    });

    testWidgets('the timeline is rebuilt when a room update adds a member', (
      tester,
    ) async {
      await openChat(tester);
      final eventList = _eventList(tester);

      client.room.setBobMembership(Membership.join);
      await updateRoom(tester);

      expect(identical(_eventList(tester), eventList), isFalse);
    });

    testWidgets('the timeline is rebuilt when a reader leaves the room', (
      tester,
    ) async {
      client.room
        ..setBobMembership(Membership.join)
        ..receiptState.global.otherUsers[_bob] = LatestReceiptStateData(
          r'$first',
          1,
        );
      await openChat(tester);
      final eventList = _eventList(tester);

      client.room.setBobMembership(Membership.leave);
      await updateRoom(tester);

      expect(identical(_eventList(tester), eventList), isFalse);
    });

    testWidgets('the pin bar is rebuilt when a room update brings the first '
        'pin', (tester) async {
      await openChat(tester);
      final pinBar = tester.widget<PinnedEventsView>(
        find.byType(PinnedEventsView),
      );

      client.room.pin([r'$first']);
      await updateRoom(tester);

      expect(
        identical(
          tester.widget<PinnedEventsView>(find.byType(PinnedEventsView)),
          pinBar,
        ),
        isFalse,
      );
    });

    testWidgets('the composer goes away when a room update takes away the '
        'right to send', (tester) async {
      await openChat(tester);
      expect(find.byType(ChatInputRow), findsOneWidget);

      client.room.requireLevelToSend(100);
      await updateRoom(tester);

      expect(find.byType(ChatInputRow), findsNothing);
    });
  });

  testWidgets('the app bar shows the new room name on a room update', (
    tester,
  ) async {
    client.room.rename('Design');
    await openChat(tester);
    expect(_inAppBar('Design'), findsOneWidget);

    client.room.rename('Design review');
    await updateRoom(tester);

    expect(_inAppBar('Design review'), findsOneWidget);
  });

  testWidgets('the thread banner shows once a room update clears the main '
      'unread count', (tester) async {
    store = _Store([_unreadThread]);
    client.room.notificationCount = 1;
    await openChat(tester);
    expect(find.byType(UnreadThreadBanner), findsNothing);

    client.room.notificationCount = 0;
    await updateRoom(tester);

    expect(find.byType(UnreadThreadBanner), findsOneWidget);
  });

  testWidgets('the scroll-down badge follows the unread count of room '
      'updates', (tester) async {
    await openChat(tester);
    tester
            .state<ChatController>(find.byType(Chat))
            .showScrollDownButtonNotifier
            .value =
        true;

    client.room.notificationCount = 3;
    await updateRoom(tester);
    expect(
      tester.widget<UnreadCountBadge>(find.byType(UnreadCountBadge)).count,
      3,
    );

    client.room.notificationCount = 5;
    await updateRoom(tester);
    expect(
      tester.widget<UnreadCountBadge>(find.byType(UnreadCountBadge)).count,
      5,
    );
  });
}
