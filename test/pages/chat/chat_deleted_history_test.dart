import 'dart:async';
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
import 'package:twake_chat/config/themes.dart';
import 'package:twake_chat/data/deleted_chats/sources/deleted_chats_account_data.dart';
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
import 'package:twake_chat/providers/active_matrix_client_provider.dart';
import 'package:twake_chat/pages/chat/events/audio_message/audio_player_widget.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';
import 'package:twake_chat/widgets/matrix.dart';
import 'package:visibility_detector/visibility_detector.dart';

import '../../fake_client.dart';

const _roomId = '!room:example.org';
const _me = '@alice:example.org';
const _beforeTs = 1000000;
const _before = 'Sent before the deletion';
const _after = 'Sent after the deletion';

class _Client extends Client {
  _Client()
    : super(
        'chat-deleted-history-test',
        httpClient: FakeMatrixApi(),
        database: MockDatabase(),
      );

  late final _Room room = _Room(this);

  void deleteChat() => accountData[deletedChatsAccountDataType] = BasicEvent(
    type: deletedChatsAccountDataType,
    content: {
      _roomId: {'before_ts': _beforeTs},
    },
  );

  @override
  String? get userID => _me;

  @override
  PushruleEvaluator get pushruleEvaluator => PushruleEvaluator.fromRuleset(
    PushRuleSet(
      override: [
        PushRule(
          ruleId: 'every_message',
          default$: false,
          enabled: true,
          conditions: [],
          actions: [
            'notify',
            {'set_tweak': 'highlight'},
          ],
        ),
      ],
    ),
  );

  @override
  Room? getRoomById(String id) => id == _roomId ? room : null;

  @override
  Future<void> postReceipt(
    String roomId,
    ReceiptType receiptType,
    String eventId, {
    String? threadId,
  }) async {}

  @override
  Future<void> setReadMarker(
    String roomId, {
    String? mFullyRead,
    String? mRead,
    String? mReadPrivate,
  }) async {}
}

class _Room extends Room {
  _Room(Client client) : super(id: _roomId, client: client);

  int historyRequests = 0;

  final loadedAround = <String>[];

  final lookedUp = <String>[];

  final slowLookup = Completer<void>();

  @override
  Future<void> setReadMarker(
    String? eventId, {
    String? mRead,
    bool? public,
  }) async {}

  @override
  Future<Event?> getEventById(String eventID) async {
    lookedUp.add(eventID);
    if (eventID.startsWith(r'$gone')) throw Exception('offline');
    if (eventID.startsWith(r'$slow')) await slowLookup.future;
    return _message(
      this,
      eventID,
      'Elsewhere',
      eventID.startsWith(r'$old') ? _beforeTs - 1 : _beforeTs + 1,
    );
  }

  @override
  Future<Timeline> getTimeline({
    void Function(int index)? onChange,
    void Function(int index)? onRemove,
    void Function(int insertID)? onInsert,
    void Function()? onNewEvent,
    void Function()? onUpdate,
    String? eventContextId,
    int? limit = Room.defaultHistoryCount,
  }) async {
    if (eventContextId != null) loadedAround.add(eventContextId);
    return _Timeline(
      room: this,
      chunk: TimelineChunk(
        events: [
          _message(this, r'$new', _after, _beforeTs + 1),
          _message(this, r'$old', _before, _beforeTs),
          _message(this, r'$marker', 'Read up to here', _beforeTs - 2),
        ],
      ),
      onUpdate: onUpdate,
    );
  }
}

class _Timeline extends Timeline {
  _Timeline({required super.room, required super.chunk, super.onUpdate});

  @override
  bool get canRequestHistory => true;

  @override
  Future<void> requestHistory({
    int historyCount = Room.defaultHistoryCount,
    StateFilter? filter,
  }) async => (room as _Room).historyRequests++;
}

Event _message(Room room, String id, String body, int ts) => Event(
  content: {'body': body, 'msgtype': MessageTypes.Text},
  type: EventTypes.Message,
  eventId: id,
  senderId: '@bob:example.org',
  originServerTs: DateTime.fromMillisecondsSinceEpoch(ts),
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
    await tester.pumpAndSettle();
    await settle(tester);
  }

  Finder message(String body) => find.textContaining(body, findRichText: true);

  testWidgets('a chat never deleted shows and loads its older messages', (
    tester,
  ) async {
    await openChat(tester);

    expect(message(_before), findsWidgets);
    expect(message(_after), findsWidgets);
    expect(client.room.historyRequests, isPositive);
  });

  testWidgets('a deleted chat shows only the newer messages and loads no '
      'older ones', (tester) async {
    client.deleteChat();

    await openChat(tester);

    expect(message(_before), findsNothing);
    expect(message(_after), findsWidgets);
    expect(client.room.historyRequests, 0);
    expect(find.byIcon(Icons.refresh_outlined), findsNothing);
  });

  testWidgets('a deletion from another device applies to the open chat', (
    tester,
  ) async {
    await openChat(tester);

    client.deleteChat();
    client.onSync.add(
      SyncUpdate(
        nextBatch: '',
        accountData: [client.accountData[deletedChatsAccountDataType]!],
      ),
    );
    await settle(tester);

    expect(message(_before), findsNothing);
    expect(message(_after), findsWidgets);
  });

  testWidgets('a deletion from another device drops its unread mentions', (
    tester,
  ) async {
    client.room.roomAccountData['m.fully_read'] = BasicEvent(
      type: 'm.fully_read',
      content: {'event_id': r'$marker'},
    );
    await openChat(tester);
    final chat = tester.state<ChatController>(find.byType(Chat));
    expect(chat.unreadMentionEventIds, [r'$old', r'$new']);

    client.deleteChat();
    client.onSync.add(
      SyncUpdate(
        nextBatch: '',
        accountData: [client.accountData[deletedChatsAccountDataType]!],
      ),
    );
    await settle(tester);

    expect(chat.unreadMentionEventIds, [r'$new']);
  });

  Future<ChatController> openForJumps(WidgetTester tester) async {
    await openChat(tester);
    return tester.state<ChatController>(find.byType(Chat));
  }

  Future<void> jump(
    WidgetTester tester,
    ChatController chat,
    String eventId,
  ) async {
    unawaited(chat.scrollToEventId(eventId));
    await settle(tester);
  }

  testWidgets('a jump to a deleted message does not load around it', (
    tester,
  ) async {
    client.deleteChat();
    final chat = await openForJumps(tester);

    await jump(tester, chat, r'$old-elsewhere');

    expect(client.room.loadedAround, isEmpty);

    await jump(tester, chat, r'$new-elsewhere');

    expect(client.room.loadedAround, [r'$new-elsewhere']);
  });

  testWidgets('a jump in a chat never deleted does not date its target', (
    tester,
  ) async {
    final chat = await openForJumps(tester);

    await jump(tester, chat, r'$old-elsewhere');

    expect(client.room.lookedUp, isNot(contains(r'$old-elsewhere')));
    expect(client.room.loadedAround, [r'$old-elsewhere']);
  });

  testWidgets('a jump goes on when its target cannot be dated', (tester) async {
    client.deleteChat();
    final chat = await openForJumps(tester);

    await jump(tester, chat, r'$gone');

    expect(client.room.loadedAround, [r'$gone']);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a jump overtaken while its target is dated loads nothing', (
    tester,
  ) async {
    client.deleteChat();
    final chat = await openForJumps(tester);

    await jump(tester, chat, r'$slow');
    await jump(tester, chat, r'$new-elsewhere');
    client.room.slowLookup.complete();
    await settle(tester);

    expect(client.room.loadedAround, [r'$new-elsewhere']);
  });
}
