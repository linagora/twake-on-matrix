import 'dart:io';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:twake_chat/data/scheduled_message/datasources_impl/scheduled_message_source.provider.dart';
import 'package:just_audio/just_audio.dart';
import 'package:matrix/matrix.dart';
// ignore: implementation_imports
import 'package:matrix/src/models/timeline_chunk.dart';
import 'package:provider/provider.dart' as provider;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:twake_chat/config/app_config.dart';
import 'package:twake_chat/config/themes.dart';
import 'package:twake_chat/data/drive/datasources_impl/drive_file_download_source.provider.dart';
import 'package:twake_chat/data/drive/datasources_impl/drive_intent_source.provider.dart';
import 'package:twake_chat/data/drive/datasources_impl/drive_upload_limit_source.provider.dart';
import 'package:twake_chat/di/global/get_it_initializer.dart';
import 'package:twake_chat/domain/model/file_info/file_info.dart';
import 'package:twake_chat/domain/drive/entities/drive_config.dart';
import 'package:twake_chat/domain/drive/entities/drive_download_outcome.dart';
import 'package:twake_chat/domain/drive/entities/drive_id_token.dart';
import 'package:twake_chat/domain/drive/entities/drive_intent.dart';
import 'package:twake_chat/domain/drive/entities/drive_picked_file.dart';
import 'package:twake_chat/domain/drive/entities/drive_picker_options.dart';
import 'package:twake_chat/domain/drive/entities/drive_session.dart';
import 'package:twake_chat/domain/drive/sources/drive_file_download_source.dart';
import 'package:twake_chat/domain/drive/sources/drive_intent_source.dart';
import 'package:twake_chat/domain/drive/sources/drive_upload_limit_source.dart';
import 'package:twake_chat/domain/reactions/usecases/get_recent_reactions_usecase.dart';
import 'package:twake_chat/domain/reactions/usecases/get_recent_reactions_usecase.provider.dart';
import 'package:twake_chat/domain/repository/reactions/reactions_repository.dart';
import 'package:twake_chat/domain/thread/entities/thread_replies_page.dart';
import 'package:twake_chat/domain/thread/repositories/thread_repository.dart';
import 'package:twake_chat/domain/thread/usecases/get_thread_replies_use_case.dart';
import 'package:twake_chat/domain/thread/usecases/get_thread_replies_use_case.provider.dart';
import 'package:twake_chat/domain/usecase/room/ban_user_interactor.dart';
import 'package:twake_chat/domain/usecase/room/chat_get_pinned_events_interactor.dart';
import 'package:twake_chat/domain/usecase/room/delete_event_interactor.dart';
import 'package:twake_chat/domain/usecase/room/unblock_user_interactor.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/chat/chat.dart';
import 'package:twake_chat/pages/chat/chat_actions.dart';
import 'package:twake_chat/pages/chat/chat_pinned_events/pinned_events_controller.dart';
import 'package:twake_chat/pages/chat/events/audio_message/audio_player_widget.dart';
import 'package:twake_chat/pages/chat/events/message/message.dart';
import 'package:twake_chat/pages/chat/reply_display.dart';
import 'package:twake_chat/pages/drive_picker/drive_picker_controller.dart';
import 'package:twake_chat/pages/drive_picker/providers/drive_picker_platform.provider.dart';
import 'package:twake_chat/pages/drive_picker/states/drive_picker_preparation.dart';
import 'package:twake_chat/providers/drive_config_provider.dart';
import 'package:twake_chat/providers/drive_session_provider.dart';
import 'package:twake_chat/utils/background_push.dart';
import 'package:twake_chat/utils/manager/upload_manager/upload_manager.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/thread/thread_send_target.dart';
import 'package:twake_chat/utils/network_connection_service.dart';
import 'package:twake_chat/utils/platform_infos.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';
import 'package:twake_chat/utils/search/search_engine.dart';
import 'package:twake_chat/utils/thread_unread/thread_unread_store.provider.dart';
import 'package:twake_chat/widgets/matrix.dart';
import 'package:twake_chat/widgets/twake_app.dart';
import 'package:twake_drive_picker/core.dart';
import 'package:twake_drive_picker/ui.dart';

import '../../../domain/scheduled_message/usecases/fake_scheduled_message_source.dart';
import '../../../fake_client.dart';
import '../../../providers/fake_active_account.dart';

const _roomId = '!room:example.org';
const _rootId = r'$root:example.org';
const _r1 = r'$r1:example.org';
const _me = '@alice:example.org';

class _Client extends Client {
  _Client()
    : super(
        'chat-thread-drive-test',
        httpClient: FakeMatrixApi(),
        database: MockDatabase(),
      );

  @override
  String? get userID => _me;
}

/// What the room received: the text, and where it went.
typedef _Sent = ({
  String text,
  String? rootId,
  String? lastEventId,
  String? quotedId,
});

class _Room extends Room {
  _Room(Client client)
    : super(id: _roomId, client: client, membership: Membership.join);

  /// The live timeline of the room, newest first.
  final List<Event> live = [];
  final List<Timeline> _timelines = [];
  final Map<String, Event> known = {};
  final List<_Sent> sent = [];

  @override
  Future<void> postLoad() async {}

  @override
  Future<Event?> getEventById(String eventID) async => known[eventID];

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
    final timeline = Timeline(
      room: this,
      chunk: TimelineChunk(events: live),
      onUpdate: onUpdate,
    );
    _timelines.add(timeline);
    return timeline;
  }

  /// A reply of the thread reaches the live timeline.
  void arrive(Event event) {
    live.insert(0, event);
    for (final timeline in _timelines) {
      timeline.onUpdate?.call();
    }
  }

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

class _ThreadRepository implements ThreadRepository<Event> {
  List<Event> replies = const [];

  @override
  Future<ThreadRepliesPage<Event>> getReplies(
    String roomId,
    ThreadRepliesRequest request,
  ) async => ThreadRepliesPage(replies: replies, nextBatch: null);
}

class _NoRecentReactions implements ReactionsRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);

  @override
  Future<List<String>> getRecentReactions() async => const [];
}

/// The files queued for upload, and where they were told to go.
typedef _Queued = ({ThreadSendTarget? thread, String? quotedId, int count});

class _Uploads extends Fake implements UploadManager {
  final List<_Queued> queued = [];

  @override
  Future<void> failInterruptedUploads(Iterable<Event> events) async {}

  @override
  Future<void> uploadFileMobile({
    required Room room,
    required List<FileInfo> fileInfos,
    String? caption,
    Event? inReplyTo,
    ThreadSendTarget? thread,
    bool copiedForSend = false,
  }) async {
    queued.add((
      thread: thread,
      quotedId: inReplyTo?.eventId,
      count: fileInfos.length,
    ));
  }
}

class _NoLimit implements DriveUploadLimitSource {
  @override
  Future<int?> read() async => null;
}

/// The loading dialog starts its task in `initState`, where Riverpod refuses a
/// provider change in debug: the test starts the pick one turn later.
class _DeferredPicker extends DrivePickerController {
  @override
  Future<DrivePickerPreparation> prepare(
    DrivePickerOptions options, {
    required Future<int?> Function() maxAttachmentBytes,
  }) async {
    await Future<void>.delayed(Duration.zero);
    return super.prepare(options, maxAttachmentBytes: maxAttachmentBytes);
  }
}

class _IdlePlayer extends Fake implements AudioPlayer {
  @override
  bool get playing => false;
}

class _FakeMatrixState extends Fake implements MatrixState {
  _FakeMatrixState(this.client);

  @override
  final Client client;

  @override
  final AudioPlayer audioPlayer = _IdlePlayer();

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

class _Session extends DriveSessionNotifier {
  @override
  DriveSession? build() => null;

  @override
  Future<DriveSession> obtain() async => DriveSession(
    idToken: DriveIdToken(value: 'token', expiresAt: DateTime.utc(2030)),
    platformUrl: Uri.parse('https://alice.twake.example'),
  );
}

class _IntentSource implements DriveIntentSource {
  @override
  Future<DriveIntent> createIntent({
    required DriveSession session,
    required Future<DriveSession> Function() renewSession,
    required DrivePickerOptions options,
  }) async => DriveIntent(
    intentId: 'intent',
    intentUrl: Uri.parse('https://drive.example/#/intents/1'),
  );
}

class _Downloads implements DriveFileDownloadSource {
  @override
  Future<List<DriveDownloadOutcome>> downloadAll(
    List<DrivePickedFile> files, {
    required int? maxBytes,
    void Function(int index, DriveDownloadOutcome outcome)? onOutcome,
  }) async {
    final outcomes = <DriveDownloadOutcome>[
      for (final f in files)
        DriveDownloaded(
          DriveDownloadedFile(name: f.name, path: '/tmp/${f.name}', size: 1),
        ),
    ];
    for (var i = 0; i < outcomes.length; i++) {
      onOutcome?.call(i, outcomes[i]);
    }
    return outcomes;
  }
}

/// Stands in for the Drive page: one button picks two links, one picks a file.
class _PickerPlatform extends DrivePickerPlatform {
  const _PickerPlatform();

  @override
  bool get isBridgeSupported => false;

  @override
  bool get isBridgeAvailable => false;

  @override
  Future<dynamic> fetchJson({
    required String method,
    required String path,
    Object? body,
    Map<String, String>? headers,
  }) => throw UnsupportedError('no bridge');

  @override
  StopWindowMessageListener listenToWindowMessages(
    WindowMessageCallback onMessage, {
    Object? Function()? expectedFrame,
  }) => () {};

  @override
  Widget buildModal({
    required DriveIntentLoader intentLoader,
    required WorkplaceFilePickerConfigRequest filePickerConfig,
    required DriveIntentImageAssets imageAssets,
    required DriveIconButtonBuilder iconButtonBuilder,
    required WorkplaceLogger logger,
  }) => const SizedBox();

  @override
  Widget buildView({
    required DriveIntentLoader intentLoader,
    required WorkplaceFilePickerConfigRequest filePickerConfig,
    required DriveIntentImageAssets? imageAssets,
    required DriveIconButtonBuilder iconButtonBuilder,
    required WorkplaceLogger logger,
    ValueChanged<DrivePickOutcome>? onResult,
    VoidCallback? onClose,
  }) => Column(
    children: [
      TextButton(
        key: const Key('pick-links'),
        onPressed: () {
          onResult?.call(DrivePickOutcomePicked([_doc('a.pdf', link: true)]));
          onClose?.call();
        },
        child: const Text('links'),
      ),
      TextButton(
        key: const Key('pick-file'),
        onPressed: () {
          onResult?.call(DrivePickOutcomePicked([_doc('a.pdf')]));
          onClose?.call();
        },
        child: const Text('file'),
      ),
    ],
  );
}

DriveDocument _doc(String name, {bool link = false}) => DriveDocument(
  id: name,
  name: name,
  size: 1,
  sharingLink: link ? Uri.parse('https://x.example/s/$name') : null,
  downloadLink: link ? null : Uri.parse('https://x.example/d/$name'),
);

Event _event(Room room, String eventId, int minute, {bool inThread = true}) =>
    Event(
      type: EventTypes.Message,
      content: {
        'msgtype': MessageTypes.Text,
        'body': 'text of $eventId',
        if (inThread)
          'm.relates_to': {
            'rel_type': RelationshipTypes.thread,
            'event_id': _rootId,
            'is_falling_back': true,
            'm.in_reply_to': {'event_id': _rootId},
          },
      },
      eventId: eventId,
      senderId: '@bob:example.org',
      originServerTs: DateTime.utc(2026, 11, 16, 10, minute),
      status: EventStatus.synced,
      room: room,
    );

/// The chat screen on a phone, with Add from Drive offered and a fake Drive.
class _Screen {
  final client = _Client();
  late final room = _Room(client);
  final threads = _ThreadRepository();
  final uploads = _Uploads();

  /// The overrides of the thread providers, set by the test.
  List<Override> threadOverrides = const [];

  Future<void> open(WidgetTester tester, {required bool thread}) async {
    tester.view.physicalSize = const Size(390, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    client.rooms.add(room);
    room.known[_rootId] = _event(room, _rootId, 0, inThread: false);
    threads.replies = [_event(room, _r1, 1)];
    final router = GoRouter(
      navigatorKey: TwakeApp.routerKey,
      initialLocation: thread
          ? '/rooms/$_roomId/threads/$_rootId'
          : '/rooms/$_roomId',
      routes: [
        GoRoute(
          path: '/rooms/:roomId',
          builder: (context, state) => const Chat(roomId: _roomId),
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
    await tester.pumpWidget(_app(router));
    await tester.pump(const Duration(seconds: 1));
  }

  Widget _app(GoRouter router) => ProviderScope(
    overrides: [
      ...activeAccountOverrides(client),
      ...threadOverrides,
      ..._driveOverrides(),
      ..._scheduleOverrides(),
    ],
    child: provider.Provider<MatrixState>.value(
      value: _FakeMatrixState(client),
      child: MaterialApp.router(
        locale: const Locale('en'),
        localizationsDelegates: const [
          ...L10n.localizationsDelegates,
          ...DrivePickerLocalizations.localizationsDelegates,
        ],
        supportedLocales: L10n.supportedLocales,
        routerConfig: router,
        builder: (context, child) => Theme(
          data: TwakeThemes.buildTheme(context, Brightness.light),
          child: child!,
        ),
      ),
    ),
  );

  List<Override> _scheduleOverrides() => [
    scheduledMessageSourceProvider.overrideWithValue(
      FakeScheduledMessageSource(),
    ),
  ];

  List<Override> _driveOverrides() => [
    driveConfigProvider.overrideWithValue(
      const DriveConfig(ssoUrl: 'https://sso.example', ssoClientId: 'c'),
    ),
    drivePickerControllerProvider.overrideWith(_DeferredPicker.new),
    driveSessionProvider.overrideWith(_Session.new),
    driveIntentSourceProvider.overrideWithValue(_IntentSource()),
    driveFileDownloadSourceProvider.overrideWithValue(_Downloads()),
    drivePickerPlatformProvider.overrideWithValue(const _PickerPlatform()),
    driveUploadLimitSourceProvider(client).overrideWithValue(_NoLimit()),
  ];
}

extension on _Screen {
  /// "+" then "Add from Drive": the picker opens.
  Future<void> openDrivePicker(WidgetTester tester) async {
    await tester.tap(find.byType(PopupMenuButton<AttachmentMenuAction>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add from Drive'));
    await tester.pumpAndSettle();
  }

  /// Same as [openDrivePicker], for a composer whose "+" the reply banner
  /// covers in this test: the screen is asked for the menu action.
  Future<void> openDrivePickerBehindBanner(WidgetTester tester) async {
    final chat = tester.element(find.byType(Chat));
    tester
        .state<ChatController>(find.byType(Chat))
        .onAttachmentMenuSelected(chat, AttachmentMenuAction.drive);
    await tester.pumpAndSettle();
  }

  Future<void> pick(WidgetTester tester, String button) async {
    await tester.tap(find.byKey(Key(button)));
    await tester.pumpAndSettle();
  }

  /// A swipe on a message starts a quote reply to it.
  Future<void> quote(WidgetTester tester, String eventId) async {
    final bubble = find.byWidgetPredicate(
      (w) => w is Message && w.event.eventId == eventId,
    );
    await tester.drag(bubble, const Offset(-300, 0));
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
    await tester.pump(TwakeThemes.animationDuration);
    expect(
      find.descendant(
        of: find.byType(ReplyDisplay),
        matching: find.text('text of $eventId'),
      ),
      findsOneWidget,
      reason: 'the reply banner shows the quoted message',
    );
  }
}

Future<void> _leave(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 31));
}

/// Review of PR #3858 (jbrnzl, nqhhdev): what the user adds from Drive on a
/// thread screen stays in the thread, with the quote chosen when the user
/// tapped "Add from Drive".
void main() {
  late _Screen screen;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    final enabled = AppConfig.threadsEnabled;
    AppConfig.threadsEnabled = true;
    addTearDown(() => AppConfig.threadsEnabled = enabled);
    // The Add from Drive menu is the phone's: the host of the test is not one.
    PlatformInfos.isTestingForIOS = true;
    addTearDown(() => PlatformInfos.isTestingForIOS = false);
    screen = _Screen();
    screen.threadOverrides = [
      getThreadRepliesUseCaseProvider(
        screen.client,
      ).overrideWithValue(GetThreadRepliesUseCase<Event>(screen.threads)),
      getRecentReactionsUseCaseProvider.overrideWithValue(
        GetRecentReactionsUseCase(_NoRecentReactions()),
      ),
      threadUnreadStoreProvider.overrideWith((ref, _) => null),
    ];
    getIt
      ..registerSingleton(ResponsiveUtils())
      ..registerSingleton(NetworkConnectionService(Connectivity()))
      ..registerSingleton(ChatGetPinnedEventsInteractor())
      ..registerFactory(PinnedEventsController.new)
      ..registerSingleton(UnblockUserInteractor())
      ..registerSingleton(DeleteEventInteractor())
      ..registerSingleton(BanUserInteractor())
      ..registerSingleton(const SearchEngine())
      ..registerSingleton<UploadManager>(screen.uploads);
  });

  tearDown(() async => getIt.reset());

  group('links picked from Drive', () {
    testWidgets('on a thread screen go to the thread, after its last reply', (
      tester,
    ) async {
      await screen.open(tester, thread: true);
      await screen.openDrivePicker(tester);
      await screen.pick(tester, 'pick-links');

      expect(screen.room.sent, hasLength(1));
      expect(screen.room.sent.single.rootId, _rootId);
      expect(screen.room.sent.single.lastEventId, _r1);
      expect(screen.room.sent.single.quotedId, isNull);
      await _leave(tester);
    });

    testWidgets('on a thread screen quoting the root keep the quote and '
        'the thread', (tester) async {
      await screen.open(tester, thread: true);
      await screen.quote(tester, _rootId);
      await screen.openDrivePickerBehindBanner(tester);
      await screen.pick(tester, 'pick-links');

      expect(screen.room.sent, hasLength(1));
      expect(screen.room.sent.single.rootId, _rootId);
      expect(screen.room.sent.single.quotedId, _rootId);
      await _leave(tester);
    });

    testWidgets('in the main room go to no thread', (tester) async {
      await screen.open(tester, thread: false);
      await screen.openDrivePicker(tester);
      await screen.pick(tester, 'pick-links');

      expect(screen.room.sent, hasLength(1));
      expect(screen.room.sent.single.rootId, isNull);
      expect(screen.room.sent.single.lastEventId, isNull);
      await _leave(tester);
    });

    testWidgets('go where the thread was when the user tapped, even if a '
        'reply arrives while the pick is open', (tester) async {
      await screen.open(tester, thread: true);
      await screen.openDrivePicker(tester);
      screen.room.arrive(_event(screen.room, r'$r2', 2));
      await tester.pump(const Duration(seconds: 1));
      expect(
        find.byWidgetPredicate(
          (w) => w is Message && w.event.eventId == r'$r2',
          skipOffstage: false,
        ),
        findsOneWidget,
        reason: 'the new reply reached the thread while the picker is open',
      );
      await screen.pick(tester, 'pick-links');

      expect(screen.room.sent.single.lastEventId, _r1);
      await _leave(tester);
    });
  });

  group('files picked from Drive', () {
    testWidgets('on a thread screen are queued for the thread', (tester) async {
      await screen.open(tester, thread: true);
      await screen.openDrivePicker(tester);
      await screen.pick(tester, 'pick-file');

      expect(screen.uploads.queued, hasLength(1));
      expect(screen.uploads.queued.single.thread?.rootEventId, _rootId);
      expect(screen.uploads.queued.single.thread?.lastEventId, _r1);
      expect(screen.uploads.queued.single.quotedId, isNull);
      await _leave(tester);
    });

    testWidgets('on a thread screen quoting the root keep quote and thread', (
      tester,
    ) async {
      await screen.open(tester, thread: true);
      await screen.quote(tester, _rootId);
      await screen.openDrivePickerBehindBanner(tester);
      await screen.pick(tester, 'pick-file');

      expect(screen.uploads.queued.single.thread?.rootEventId, _rootId);
      expect(screen.uploads.queued.single.quotedId, _rootId);
      await _leave(tester);
    });

    testWidgets('in the main room are queued for no thread', (tester) async {
      await screen.open(tester, thread: false);
      await screen.openDrivePicker(tester);
      await screen.pick(tester, 'pick-file');

      expect(screen.uploads.queued, hasLength(1));
      expect(screen.uploads.queued.single.thread, isNull);
      await _leave(tester);
    });

    testWidgets('go where the thread was when the user tapped', (tester) async {
      await screen.open(tester, thread: true);
      await screen.openDrivePicker(tester);
      screen.room.arrive(_event(screen.room, r'$r2', 2));
      await tester.pump(const Duration(seconds: 1));
      await screen.pick(tester, 'pick-file');

      expect(screen.uploads.queued.single.thread?.lastEventId, _r1);
      await _leave(tester);
    });
  });
}
