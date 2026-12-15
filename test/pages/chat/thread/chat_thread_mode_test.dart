import 'dart:async';
import 'dart:io';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/utils/platform_infos.dart';
import 'package:twake_chat/domain/drive/entities/drive_config.dart';
import 'package:twake_chat/providers/drive_config_provider.dart';
import 'package:go_router/go_router.dart';
import 'package:matrix/matrix.dart';
// ignore: implementation_imports
import 'package:matrix/src/models/timeline_chunk.dart';
// ignore: implementation_imports
import 'package:matrix/src/utils/cached_stream_controller.dart';
import 'package:provider/provider.dart' as provider;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:twake_chat/data/connection/datasources_impl/connection_datasource_impl.provider.dart';
import 'package:twake_chat/data/scheduled_message/datasources_impl/scheduled_message_source.provider.dart';
import 'package:twake_chat/config/app_config.dart';
import 'package:twake_chat/config/themes.dart';
import 'package:twake_chat/di/global/get_it_initializer.dart';
import 'package:twake_chat/domain/model/thread/thread_ref.dart';
import 'package:twake_chat/domain/model/thread/thread_unread.dart';
import 'package:twake_chat/domain/reactions/usecases/get_recent_reactions_usecase.dart';
import 'package:twake_chat/domain/reactions/usecases/get_recent_reactions_usecase.provider.dart';
import 'package:twake_chat/domain/repository/reactions/reactions_repository.dart';
import 'package:twake_chat/domain/thread/entities/thread_replies_page.dart';
import 'package:twake_chat/domain/thread/repositories/thread_repository.dart';
import 'package:twake_chat/domain/thread/usecases/get_thread_replies_use_case.dart';
import 'package:twake_chat/domain/thread/usecases/get_thread_replies_use_case.provider.dart';
import 'package:twake_chat/domain/usecase/room/chat_get_pinned_events_interactor.dart';
import 'package:twake_chat/domain/usecase/room/delete_event_interactor.dart';
import 'package:twake_chat/domain/usecase/room/unblock_user_interactor.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/chat/chat.dart';
import 'package:twake_chat/pages/chat/schedule/providers/schedule_message_controller.dart';
import 'package:twake_chat/pages/chat/chat_pinned_events/pinned_events_controller.dart';
import 'package:twake_chat/pages/chat/events/audio_message/audio_player_widget.dart';
import 'package:twake_chat/pages/chat/events/message/message.dart';
import 'package:twake_chat/pages/chat/events/message/swipeable_message.dart';
import 'package:twake_chat/widgets/swipeable.dart';
import 'package:twake_chat/pages/chat/events/reply_content.dart';
import 'package:twake_chat/pages/chat/reply_display.dart';
import 'package:twake_chat/utils/background_push.dart';
import 'package:twake_chat/utils/manager/upload_manager/upload_manager.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';
import 'package:twake_chat/utils/search/search_engine.dart';
import 'package:twake_chat/utils/thread_unread/thread_unread_access.dart';
import 'package:twake_chat/utils/thread_unread/thread_unread_store.provider.dart';
import 'package:twake_chat/widgets/matrix.dart';

import '../../../domain/scheduled_message/usecases/fake_scheduled_message_source.dart';
import '../../../fake_client.dart';
import '../../../providers/fake_active_account.dart';

const _roomId = '!room:example.org';
const _rootId = r'$root:example.org';
const _r1 = r'$r1:example.org';
const _me = '@alice:example.org';

/// A stream that counts who listens to it right now.
class _Watched<T> extends CachedStreamController<T> {
  int listeners = 0;

  @override
  Stream<T> get stream {
    final source = super.stream;
    StreamSubscription<T>? subscription;
    late final StreamController<T> watched;
    watched = StreamController<T>(
      onListen: () {
        listeners++;
        subscription = source.listen(watched.add, onError: watched.addError);
      },
      onCancel: () {
        listeners--;
        return subscription?.cancel();
      },
    );
    return watched.stream;
  }
}

class _Client extends Client {
  _Client()
    : super(
        'chat-thread-mode-test',
        httpClient: FakeMatrixApi(),
        database: MockDatabase(),
      );

  @override
  String? get userID => _me;

  final _Watched<Event> _onTimelineEvent = _Watched();

  @override
  _Watched<Event> get onTimelineEvent => _onTimelineEvent;
}

/// A text sent, as the room received it; [quotedId]: the message it quotes.
typedef _Sent = ({
  String text,
  String? rootId,
  String? lastEventId,
  String? quotedId,
});

/// The room of the thread: its live timeline is [liveEvents], the root comes
/// from [rootLoad], and the texts sent land in [sent].
class _Room extends Room {
  _Room(Client client)
    : super(id: _roomId, client: client, membership: Membership.join);

  List<Event> Function(Room room) liveEvents = (_) => const [];

  /// Made on first use, in the zone of the test: one made in `setUp` would
  /// resume the screen outside the fake time of `testWidgets`.
  Completer<Event?> get rootLoad => _rootLoad ??= Completer();
  Completer<Event?>? _rootLoad;

  bool rootAsked = false;

  final List<_Sent> sent = [];

  final _Watched<String> _onSessionKeyReceived = _Watched();

  @override
  _Watched<String> get onSessionKeyReceived => _onSessionKeyReceived;

  /// The replies the server knows, for a quote that looks its message up.
  final Map<String, Event> known = {};

  @override
  Future<Event?> getEventById(String eventID) {
    if (eventID == _rootId) rootAsked = true;
    final reply = known[eventID];
    if (reply != null) return Future.value(reply);
    return rootLoad.future;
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
  }) async => Timeline(
    room: this,
    chunk: TimelineChunk(events: liveEvents(this)),
    onUpdate: onUpdate,
  );

  @override
  Future<void> setTyping(bool isTyping, {int? timeout}) async {}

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
    sent.add((
      text: content['body'] as String,
      rootId: threadRootEventId,
      lastEventId: threadLastEventId,
      quotedId: inReplyTo?.eventId,
    ));
    return r'$sent:example.org';
  }
}

/// Answers the first page of the thread with [page], and counts the pages
/// asked.
class _ThreadRepository implements ThreadRepository<Event> {
  Future<List<Event>> Function() page = () async => const [];

  int requests = 0;

  @override
  Future<ThreadRepliesPage<Event>> getReplies(
    String roomId,
    ThreadRepliesRequest request,
  ) async {
    requests++;
    return ThreadRepliesPage(replies: await page(), nextBatch: null);
  }
}

class _RecordingStore extends ChangeNotifier implements ThreadUnreadAccess {
  final remembered = <String>[];

  @override
  final Listenable resolvedChanges = ChangeNotifier();

  @override
  void rememberThreadReply(Event reply) => remembered.add(reply.eventId);

  @override
  int unreadCount(ThreadRef thread) => 0;

  @override
  List<ThreadUnread> threadsOf(Room room) => const [];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _NoRecentReactions implements ReactionsRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);

  @override
  Future<List<String>> getRecentReactions() async => const [];
}

/// Text replies only: nothing is uploaded.
class _NoUploads extends Fake implements UploadManager {
  @override
  Future<void> failInterruptedUploads(Iterable<Event> events) async {}
}

class _FakeMatrixState extends Fake implements MatrixState {
  _FakeMatrixState(this.client);

  @override
  final Client client;

  @override
  String? get supportChatRoomId => null;

  @override
  File? get wallpaper => null;

  @override
  BackgroundPush? get backgroundPush => null;

  @override
  final ValueNotifier<Event?> voiceMessageEvent = ValueNotifier(null);

  @override
  final ValueNotifier<AudioPlayerStatus> currentAudioStatus = ValueNotifier(
    AudioPlayerStatus.notDownloaded,
  );

  @override
  String toString({DiagnosticLevel minLevel = DiagnosticLevel.info}) =>
      '_FakeMatrixState';
}

/// A text of the thread (or its root, [inThread] false), sent at 10:[minute].
/// [quotes]: the message of the thread it answers with a quote.
Event _event(
  Room room,
  String eventId,
  int minute, {
  bool inThread = true,
  String? quotes,
  EventStatus status = EventStatus.synced,
}) => Event(
  type: EventTypes.Message,
  content: {
    'msgtype': MessageTypes.Text,
    'body': 'text of $eventId',
    if (inThread)
      'm.relates_to': {
        'rel_type': RelationshipTypes.thread,
        'event_id': _rootId,
        'is_falling_back': quotes == null,
        'm.in_reply_to': {'event_id': quotes ?? _rootId},
      },
  },
  eventId: eventId,
  senderId: '@bob:example.org',
  originServerTs: DateTime.utc(2026, 11, 16, 10, minute),
  status: status,
  room: room,
);

/// The thread mode of the chat screen (review of PR #3607, nqhhdev): a reply
/// sent from the thread screen goes to the thread, after its last synced
/// reply; a thread screen closed while it loads leaves nothing behind.
void main() {
  late _Client client;
  late _Room room;
  late _ThreadRepository threads;
  late FakeScheduledMessageSource scheduled;
  late GoRouter router;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    final threadsEnabled = AppConfig.threadsEnabled;
    AppConfig.threadsEnabled = true;
    addTearDown(() => AppConfig.threadsEnabled = threadsEnabled);
    client = _Client();
    room = _Room(client);
    client.rooms.add(room);
    threads = _ThreadRepository();
    scheduled = FakeScheduledMessageSource();
    getIt
      ..registerSingleton(ResponsiveUtils())
      ..registerSingleton(ChatGetPinnedEventsInteractor())
      ..registerFactory(PinnedEventsController.new)
      ..registerSingleton(UnblockUserInteractor())
      ..registerSingleton(DeleteEventInteractor())
      ..registerSingleton(const SearchEngine())
      ..registerSingleton<UploadManager>(_NoUploads());
  });

  tearDown(() async {
    await getIt.reset();
  });

  /// The room screen, with the thread of [_rootId] opened over it.
  Future<void> openThread(
    WidgetTester tester, {
    ThreadUnreadAccess? store,
  }) async {
    router = GoRouter(
      initialLocation: '/rooms/$_roomId/threads/$_rootId',
      routes: [
        GoRoute(
          path: '/rooms/:roomId',
          builder: (context, state) => const Text('the room'),
          routes: [
            GoRoute(
              path: 'threads/:rootId',
              builder: (context, state) =>
                  const Chat(roomId: _roomId, threadRootId: _rootId),
            ),
          ],
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          connectivityProvider.overrideWithValue(_OnlineConnectivity()),
          ...activeAccountOverrides(client),
          driveConfigProvider.overrideWithValue(
            const DriveConfig(ssoUrl: '', ssoClientId: ''),
          ),
          getThreadRepliesUseCaseProvider(
            client,
          ).overrideWithValue(GetThreadRepliesUseCase<Event>(threads)),
          getRecentReactionsUseCaseProvider.overrideWithValue(
            GetRecentReactionsUseCase(_NoRecentReactions()),
          ),
          threadUnreadStoreProvider.overrideWith((ref, _) => store),
          scheduledMessageSourceProvider.overrideWithValue(scheduled),
        ],
        child: provider.Provider<MatrixState>.value(
          value: _FakeMatrixState(client),
          child: MaterialApp.router(
            locale: const Locale('en'),
            localizationsDelegates: L10n.localizationsDelegates,
            supportedLocales: L10n.supportedLocales,
            routerConfig: router,
            builder: (context, child) => Theme(
              data: TwakeThemes.buildTheme(context, Brightness.light),
              child: child!,
            ),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  /// The user goes back to the room: the thread screen closes.
  Future<void> closeThread(WidgetTester tester) async {
    router.go('/rooms/$_roomId');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(Chat), findsNothing, reason: 'the thread is closed');
  }

  /// Lets the timers of the screen run out once the test is over.
  Future<void> leaveTheApp(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    // The typing timer of the composer lasts 30 s.
    await tester.pump(const Duration(seconds: 31));
  }

  Future<void> sendReply(WidgetTester tester, String text) async {
    await tester.enterText(find.byType(TextField), text);
    await tester.pump();
    await tester.tap(find.byTooltip('Send'));
    await tester.pump(const Duration(seconds: 1));
  }

  testWidgets('a reply sent from the thread goes to the thread, after its '
      'last synced reply', (tester) async {
    room.rootLoad.complete(_event(room, _rootId, 0, inThread: false));
    threads.page = () async => [_event(room, _r1, 1)];
    // A reply still sending is newer, but the next one does not follow it.
    room.liveEvents = (room) => [
      _event(room, r'$sending', 2, status: EventStatus.sending),
    ];
    await openThread(tester);
    await tester.pump(const Duration(seconds: 1));

    await sendReply(tester, 'hello');

    expect(room.sent, [
      (text: 'hello', rootId: _rootId, lastEventId: _r1, quotedId: null),
    ]);
    await leaveTheApp(tester);
  });

  testWidgets('the Send button of a thread does not offer to send without '
      'sound', (tester) async {
    PlatformInfos.isTestingForIOS = true;
    addTearDown(() => PlatformInfos.isTestingForIOS = false);
    room.rootLoad.complete(_event(room, _rootId, 0, inThread: false));
    threads.page = () async => [_event(room, _r1, 1)];
    await openThread(tester);
    await tester.pump(const Duration(seconds: 1));
    await tester.enterText(find.byType(TextField), 'hello');
    await tester.pump();

    expect(
      tester.state<ChatController>(find.byType(Chat)).sendMenuActions(),
      isEmpty,
    );
    await leaveTheApp(tester);
  });

  testWidgets('a thread does not ask the server about scheduling', (
    tester,
  ) async {
    PlatformInfos.isTestingForIOS = true;
    addTearDown(() => PlatformInfos.isTestingForIOS = false);
    room.rootLoad.complete(_event(room, _rootId, 0, inThread: false));
    threads.page = () async => [_event(room, _r1, 1)];
    await openThread(tester);
    await tester.pump(const Duration(seconds: 1));
    await tester.enterText(find.byType(TextField), 'hello');
    await tester.pump();

    tester.state<ChatController>(find.byType(Chat)).sendMenuActions();
    await tester.pump();

    expect(scheduled.supportChecks, 0);
    await leaveTheApp(tester);
  });

  testWidgets('a message of the room being scheduled does not hold the '
      'Send button of a thread', (tester) async {
    room.rootLoad.complete(_event(room, _rootId, 0, inThread: false));
    threads.page = () async => [_event(room, _r1, 1)];
    scheduled.scheduleGate = Completer<void>();
    await openThread(tester);
    await tester.pump(const Duration(seconds: 1));
    final scheduling =
        ProviderScope.containerOf(tester.element(find.byType(Chat))).read(
          scheduleMessageControllerProvider(
            accountId: client.clientName,
            roomId: _roomId,
          ).notifier,
        );

    final answer = scheduling.schedule(text: 'hello', sendAt: DateTime(2030));
    await tester.pump();

    expect(
      tester.state<ChatController>(find.byType(Chat)).schedulingNotifier.value,
      isFalse,
    );
    scheduled.scheduleGate!.complete();
    await answer;
    await leaveTheApp(tester);
  });

  testWidgets('the replies of a page are told to the thread counters of '
      'the account', (tester) async {
    final store = _RecordingStore();
    room.rootLoad.complete(_event(room, _rootId, 0, inThread: false));
    threads.page = () async => [_event(room, _r1, 1)];

    await openThread(tester, store: store);
    await tester.pump(const Duration(seconds: 1));

    expect(store.remembered, [_r1]);
    await leaveTheApp(tester);
  });

  testWidgets('the first reply of a thread follows its root', (tester) async {
    room.rootLoad.complete(_event(room, _rootId, 0, inThread: false));
    await openThread(tester);
    await tester.pump(const Duration(seconds: 1));

    await sendReply(tester, 'first');

    expect(room.sent, [
      (text: 'first', rootId: _rootId, lastEventId: _rootId, quotedId: null),
    ]);
    await leaveTheApp(tester);
  });

  /// Clément, 2026-11-26: on the thread screen a message offers "Reply"
  /// (quote reply) as in a room. Matrix spec v1.19, "Replies within threads":
  /// "This flag defaults to `false` when not provided, which also allows a
  /// threaded message to contain a reply itself."
  group('quote reply in a thread', () {
    const r2 = r'$r2:example.org';

    /// The banner above the composer that shows the message being answered.
    Finder inReplyBanner(String eventId) => find.descendant(
      of: find.byType(ReplyDisplay),
      matching: find.text('text of $eventId'),
    );

    /// The bubble of a message, not a quote of it.
    Finder bubbleOf(String eventId) => find.byWidgetPredicate(
      (widget) => widget is Message && widget.event.eventId == eventId,
    );

    /// A thread of two replies, open.
    Future<void> openThreadOfTwoReplies(WidgetTester tester) async {
      room.rootLoad.complete(_event(room, _rootId, 0, inThread: false));
      threads.page = () async => [_event(room, _r1, 1), _event(room, r2, 2)];
      await openThread(tester);
      await tester.pump(const Duration(seconds: 1));
      expect(bubbleOf(_r1), findsOneWidget, reason: 'the thread is loaded');
      expect(inReplyBanner(_r1), findsNothing);
    }

    /// A finger dragged to the left over a message.
    const swipe = Offset(-300, 0);

    /// Swipes [eventId] and waits until the reply banner has finished
    /// opening, as the user sees it.
    Future<void> swipeToReply(WidgetTester tester, String eventId) async {
      await tester.drag(bubbleOf(eventId), swipe);
      // The swipe ends and starts the reply.
      await tester.pump(const Duration(seconds: 1));
      // The banner starts to open, then is fully open.
      await tester.pump();
      await tester.pump(TwakeThemes.animationDuration);
    }

    testWidgets('reference: the gesture of these tests is the swipe a '
        'message answers to', (tester) async {
      final swiped = <SwipeDirection>[];
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SwipeableMessage(
              event: _event(room, _r1, 1),
              onSwipe: swiped.add,
              child: const SizedBox(height: 60, child: Text('a message')),
            ),
          ),
        ),
      );

      await tester.drag(find.text('a message'), swipe);
      await tester.pump(const Duration(seconds: 1));

      expect(swiped, [SwipeDirection.endToStart]);
    });

    testWidgets('a swipe on a message starts a reply to it: the reply banner '
        'shows that message above the composer', (tester) async {
      await openThreadOfTwoReplies(tester);

      await swipeToReply(tester, _r1);

      expect(inReplyBanner(_r1), findsOneWidget);
      expect(
        tester.getTopLeft(inReplyBanner(_r1)).dy,
        lessThan(tester.getTopLeft(find.byType(TextField)).dy),
        reason: 'the banner sits above the composer',
      );
      await leaveTheApp(tester);
    });

    testWidgets('the "Reply" action on a message shows it in the reply '
        'banner', (tester) async {
      await openThreadOfTwoReplies(tester);
      final controller = tester.state<ChatController>(find.byType(Chat));

      controller.replyAction(
        replyTo: tester.widget<Message>(bubbleOf(_r1)).event,
      );
      await tester.pump(const Duration(seconds: 1));

      expect(inReplyBanner(_r1), findsOneWidget);
      await leaveTheApp(tester);
    });

    testWidgets('a message sent while replying stays in the thread and '
        'quotes the chosen message, then the banner closes', (tester) async {
      await openThreadOfTwoReplies(tester);
      await swipeToReply(tester, _r1);

      await sendReply(tester, 'my answer');

      expect(room.sent, hasLength(1));
      expect(room.sent.single.text, 'my answer');
      expect(room.sent.single.rootId, _rootId);
      expect(room.sent.single.quotedId, _r1);
      expect(inReplyBanner(_r1), findsNothing);
      await leaveTheApp(tester);
    });

    /// Bug seen on the iOS simulator, 2026-11-26: on the thread screen of a
    /// phone, the reply banner reported "A RenderFlex overflowed by 16 px on
    /// the bottom" at each frame of its opening and of its closing after a
    /// quoted reply is sent. The user must see it open and close cleanly.
    testWidgets('on a phone, the reply banner opens and closes without '
        'overflowing at any frame', (tester) async {
      // An iPhone in portrait: the thread screen is narrow.
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await openThreadOfTwoReplies(tester);

      /// Pumps the frames of one run of the banner animation, and checks
      /// that none of them reports a layout error.
      Future<void> everyFrameOfTheAnimation(String step) async {
        const frame = Duration(milliseconds: 16);
        final frames =
            TwakeThemes.animationDuration.inMilliseconds ~/
                frame.inMilliseconds +
            2;
        for (var i = 0; i < frames; i++) {
          await tester.pump(frame);
          expect(tester.takeException(), isNull, reason: '$step, frame $i');
        }
      }

      await tester.drag(bubbleOf(_r1), swipe);
      await tester.pump(const Duration(milliseconds: 500));
      expect(tester.takeException(), isNull, reason: 'the swipe');
      await everyFrameOfTheAnimation('the banner opens');
      expect(inReplyBanner(_r1), findsOneWidget, reason: 'the banner is open');

      await tester.enterText(find.byType(TextField), 'my answer');
      await tester.pump();
      await tester.tap(find.byTooltip('Send'));
      await tester.pump();
      expect(tester.takeException(), isNull, reason: 'the send');
      await everyFrameOfTheAnimation('the banner closes');

      expect(room.sent.single.quotedId, _r1);
      expect(inReplyBanner(_r1), findsNothing, reason: 'the banner is closed');
      await leaveTheApp(tester);
    });

    testWidgets('a reply cancelled from its banner quotes nothing: the '
        'message follows the last reply of the thread', (tester) async {
      await openThreadOfTwoReplies(tester);
      await swipeToReply(tester, _r1);
      expect(inReplyBanner(_r1), findsOneWidget);

      await tester.tap(
        find.descendant(
          of: find.byType(ReplyDisplay),
          matching: find.byTooltip('Close'),
        ),
      );
      await tester.pump(const Duration(seconds: 1));
      expect(inReplyBanner(_r1), findsNothing);
      await sendReply(tester, 'never mind');

      expect(room.sent, [
        (text: 'never mind', rootId: _rootId, lastEventId: r2, quotedId: null),
      ]);
      await leaveTheApp(tester);
    });

    group('a reply that quotes a message of the thread', () {
      const quoting = r'$quoting:example.org';

      /// The quote shown in the bubble of [quoting].
      Finder quoteOf(String eventId) => find.descendant(
        of: bubbleOf(quoting),
        matching: find.descendant(
          of: find.byType(ReplyContent),
          matching: find.text('text of $eventId'),
        ),
      );

      /// A thread long enough to scroll: [_r1] is its oldest reply, and its
      /// newest one, [quoting], quotes it.
      Future<void> openLongThread(WidgetTester tester) async {
        final replies = [
          _event(room, _r1, 1),
          for (var minute = 2; minute < 40; minute++)
            _event(room, '\$filler$minute:example.org', minute),
          _event(room, quoting, 40, quotes: _r1),
        ];
        room.known[_r1] = replies.first;
        room.rootLoad.complete(_event(room, _rootId, 0, inThread: false));
        threads.page = () async => replies;
        await openThread(tester);
        await tester.pump(const Duration(seconds: 1));
        await tester.pump(const Duration(seconds: 1));
      }

      testWidgets('shows its quote above its text', (tester) async {
        await openLongThread(tester);

        expect(quoteOf(_r1), findsOneWidget);
        expect(
          tester.getTopLeft(quoteOf(_r1)).dy,
          lessThan(
            tester
                .getTopLeft(
                  find.descendant(
                    of: bubbleOf(quoting),
                    matching: find.text('text of $quoting'),
                  ),
                )
                .dy,
          ),
        );
        await leaveTheApp(tester);
      });

      testWidgets('a tap on its quote scrolls the thread to the quoted '
          'message', (tester) async {
        await openLongThread(tester);
        expect(
          bubbleOf(_r1),
          findsNothing,
          reason: 'the quoted message is far above, out of the screen',
        );

        await tester.tap(quoteOf(_r1));
        // The scroll goes page by page, one frame each.
        for (var frame = 0; frame < 40; frame++) {
          await tester.pump(const Duration(milliseconds: 100));
        }

        expect(bubbleOf(_r1).hitTestable(), findsOneWidget);
        await leaveTheApp(tester);
      });
    });
  });

  testWidgets('closing the thread while its root loads asks no page of '
      'replies, keeps no listener and shows no message', (tester) async {
    await openThread(tester);
    await tester.pump(const Duration(seconds: 1));
    expect(room.rootAsked, isTrue, reason: 'the root is loading');
    expect(
      client.onTimelineEvent.listeners,
      greaterThan(0),
      reason: 'the screen listens to the room',
    );

    await closeThread(tester);
    room.rootLoad.complete(_event(room, _rootId, 0, inThread: false));
    await tester.pump(const Duration(seconds: 1));

    expect(tester.takeException(), isNull);
    expect(threads.requests, 0);
    expect(client.onTimelineEvent.listeners, 0);
    expect(room.onSessionKeyReceived.listeners, 0);
    expect(find.byType(SnackBar), findsNothing);
    await leaveTheApp(tester);
  });

  /// Report (26/11): "I cannot open my thread on iOS". Hypothesis H3: the
  /// thread screen does not get past its loading state when its root cannot
  /// be shown: slow, missing, or not decrypted. Whatever the root does, the
  /// user reads the replies of the thread.
  group('a thread whose root cannot be shown', () {
    Finder loading() => find.byKey(const ValueKey('chat_loading_view'));
    Finder theReply() =>
        find.textContaining('text of $_r1', findRichText: true);

    setUp(() {
      threads.page = () async => [_event(room, _r1, 1)];
    });

    testWidgets('a root that never arrives: the replies show after a while, '
        'not a loading screen forever', (tester) async {
      await openThread(tester);
      await tester.pump(const Duration(seconds: 30));
      await tester.pump();

      expect(loading(), findsNothing, reason: 'still loading after 30 s');
      expect(theReply(), findsWidgets);
      await leaveTheApp(tester);
    });

    testWidgets('a root the server does not find: the replies show', (
      tester,
    ) async {
      room.rootLoad.complete(null);
      await openThread(tester);
      await tester.pump(const Duration(seconds: 1));

      expect(tester.takeException(), isNull);
      expect(loading(), findsNothing);
      expect(theReply(), findsWidgets);
      await leaveTheApp(tester);
    });

    testWidgets('a root whose load fails: the replies show', (tester) async {
      // Handled by the screen once it asks for the root.
      room.rootLoad
        ..future.ignore()
        ..completeError(MatrixException.fromJson({'errcode': 'M_NOT_FOUND'}));
      await openThread(tester);
      await tester.pump(const Duration(seconds: 1));

      expect(tester.takeException(), isNull);
      expect(loading(), findsNothing);
      expect(theReply(), findsWidgets);
      await leaveTheApp(tester);
    });

    testWidgets('a root that cannot be decrypted: the replies show', (
      tester,
    ) async {
      room.rootLoad.complete(
        Event(
          type: EventTypes.Encrypted,
          content: {
            'algorithm': AlgorithmTypes.megolmV1AesSha2,
            'ciphertext': 'AwgAEnACgAkLmt6qF84IK++J7UDH2Za1YVchHyprqTqsg',
            'device_id': 'DEVICE',
            'sender_key': 'sender-key',
            'session_id': 'unknown-session',
          },
          eventId: _rootId,
          senderId: '@bob:example.org',
          originServerTs: DateTime.utc(2026, 11, 16, 10),
          room: room,
        ),
      );
      await openThread(tester);
      await tester.pump(const Duration(seconds: 1));

      expect(tester.takeException(), isNull);
      expect(loading(), findsNothing);
      expect(theReply(), findsWidgets);
      await leaveTheApp(tester);
    });
  });

  group('a first page of replies that fails', () {
    late Completer<List<Event>> firstPage;

    setUp(() {
      threads.page = () => (firstPage = Completer()).future;
    });

    testWidgets('says so on the thread screen', (tester) async {
      room.rootLoad.complete(_event(room, _rootId, 0, inThread: false));
      await openThread(tester);
      await tester.pump(const Duration(seconds: 1));

      firstPage.completeError(Exception('offline'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      expect(find.byType(SnackBar), findsOneWidget);
      await leaveTheApp(tester);
    });

    testWidgets('after the thread was closed shows no message', (tester) async {
      room.rootLoad.complete(_event(room, _rootId, 0, inThread: false));
      await openThread(tester);
      await tester.pump(const Duration(seconds: 1));
      expect(threads.requests, 1, reason: 'the first page is on its way');

      await closeThread(tester);
      firstPage.completeError(Exception('offline'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      expect(tester.takeException(), isNull);
      expect(find.byType(SnackBar), findsNothing);
      await leaveTheApp(tester);
    });
  });

  testWidgets('a message edited a second time keeps the keys of its current '
      'version', (tester) async {
    final editing = _ContentRoom(client);
    client.rooms
      ..clear()
      ..add(editing);
    editing.rootLoad.complete(_event(editing, _rootId, 0, inThread: false));
    threads.page = () async => [_event(editing, _r1, 1)];
    await openThread(tester);
    await tester.pump(const Duration(seconds: 1));
    final controller = tester.state<ChatController>(find.byType(Chat));
    final original = _event(editing, _r1, 1);
    controller.timeline!.addAggregatedEvent(
      Event(
        type: EventTypes.Message,
        content: {
          'msgtype': MessageTypes.Text,
          'body': '* second',
          'm.new_content': {
            'msgtype': MessageTypes.Text,
            'body': 'second',
            'app.twake.chat.silent': true,
          },
          'm.relates_to': {'rel_type': RelationshipTypes.edit, 'event_id': _r1},
        },
        eventId: r'$edit:example.org',
        senderId: original.senderId,
        originServerTs: DateTime.utc(2026, 12, 8),
        room: editing,
      ),
    );
    controller.editEventNotifier.value = original;

    await sendReply(tester, 'third');

    expect(
      editing.contents.single,
      containsPair('app.twake.chat.silent', true),
    );
    await leaveTheApp(tester);
  });
}

class _ContentRoom extends _Room {
  _ContentRoom(super.client);

  final List<Map<String, Object?>> contents = [];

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
    contents.add(content);
    return r'$sent:example.org';
  }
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
