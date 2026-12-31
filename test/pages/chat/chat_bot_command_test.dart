// ignore_for_file: depend_on_referenced_packages

import 'dart:async';
import 'dart:io';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:just_audio/just_audio.dart';
import 'package:matrix/matrix.dart';
// ignore: implementation_imports
import 'package:matrix/src/models/timeline_chunk.dart';
import 'package:provider/provider.dart' as provider;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';
import 'package:twake_chat/config/themes.dart';
import 'package:twake_chat/data/scheduled_message/datasources_impl/scheduled_message_source.provider.dart';
import 'package:twake_chat/pages/assistant/providers/my_assistant_user_id_provider.dart';
import 'package:twake_chat/di/global/get_it_initializer.dart';
import 'package:twake_chat/domain/assistant/exceptions/assistant_exception.dart';
import 'package:twake_chat/domain/assistant/policy/bot_command_policy.dart';
import 'package:twake_chat/domain/drive/entities/drive_config.dart';
import 'package:twake_chat/domain/reactions/usecases/get_recent_reactions_usecase.dart';
import 'package:twake_chat/domain/reactions/usecases/get_recent_reactions_usecase.provider.dart';
import 'package:twake_chat/domain/repository/reactions/reactions_repository.dart';
import 'package:twake_chat/domain/usecase/room/chat_get_pinned_events_interactor.dart';
import 'package:twake_chat/domain/usecase/room/delete_event_interactor.dart';
import 'package:twake_chat/domain/usecase/room/unblock_user_interactor.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/chat/chat.dart';
import 'package:twake_chat/pages/chat/chat_pinned_events/pinned_events_controller.dart';
import 'package:twake_chat/pages/chat/events/audio_message/audio_player_widget.dart';
import 'package:twake_chat/providers/active_matrix_client_provider.dart';
import 'package:twake_chat/providers/drive_config_provider.dart';
import 'package:twake_chat/utils/background_push.dart';
import 'package:twake_chat/utils/manager/upload_manager/upload_manager.dart';
import 'package:twake_chat/utils/network_connection_service.dart';
import 'package:twake_chat/utils/platform_infos.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';
import 'package:twake_chat/utils/search/search_engine.dart';
import 'package:twake_chat/widgets/matrix.dart';

import '../../domain/scheduled_message/usecases/fake_scheduled_message_source.dart';
import '../../fake_client.dart';
import '../../providers/fake_active_account.dart';

const _roomId = '!room:example.org';
const _me = '@alice:example.org';
const _bot = '@bot_alice:example.org';
final _cancel = find.textContaining(RegExp(r'^cancel$', caseSensitive: false));

class _HeldPrefsStore extends InMemorySharedPreferencesStore {
  _HeldPrefsStore() : super.empty();

  final removal = Completer<void>();

  @override
  Future<bool> remove(String key) async {
    await removal.future;
    return super.remove(key);
  }
}

class _Client extends Client {
  _Client()
    : super(
        'chat-bot-command-test',
        httpClient: FakeMatrixApi(),
        database: MockDatabase(),
      );

  @override
  String? get userID => _me;
}

class _Room extends Room {
  _Room(Client client)
    : super(id: _roomId, client: client, membership: Membership.join);

  final List<String> typed = [];
  final List<Map<String, dynamic>> events = [];
  final List<String?> replies = [];
  final List<String?> edits = [];

  Completer<void>? loadGate;

  @override
  Future<void> postLoad() async => loadGate?.future;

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
    chunk: TimelineChunk(events: []),
    onUpdate: onUpdate,
  );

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
    typed.add(message);
    edits.add(editEventId);
    return r'$sent:example.org';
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
    if (content.containsKey(BotCommandPolicy.contentKey)) {
      events.add(content);
    } else {
      typed.add(content['body'] as String);
    }
    replies.add(inReplyTo?.eventId);
    edits.add(editEventId);
    return r'$sent:example.org';
  }
}

class _NoRecentReactions implements ReactionsRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);

  @override
  Future<List<String>> getRecentReactions() async => const [];
}

class _NoUploads extends Fake implements UploadManager {
  @override
  Future<void> failInterruptedUploads(Iterable<Event> events) async {}
}

class _SilentPlayer extends Fake implements AudioPlayer {
  @override
  bool get playing => false;

  @override
  Future<void> stop() async {}

  @override
  Future<void> clearAudioSources() async {}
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
  AudioPlayer get audioPlayer => _SilentPlayer();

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

void main() {
  late _Client client;
  late _Room room;
  late Future<String?> Function() assistant;
  var lookups = 0;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    client = _Client();
    room = _Room(client);
    client.rooms.add(room);
    room.setState(
      StrippedStateEvent(
        type: 'org.matrix.msc4332.commands',
        stateKey: _bot,
        senderId: _bot,
        content: {
          'commands': [
            {'syntax': 'status {detail}'},
            {'syntax': 'me {action}'},
          ],
        },
      ),
    );
    room.setState(User(_bot, membership: 'join', room: room));
    lookups = 0;
    assistant = () async => null;
    getIt
      ..registerSingleton(ResponsiveUtils())
      ..registerSingleton(NetworkConnectionService(Connectivity()))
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

  Future<void> openChat(WidgetTester tester) async {
    final router = GoRouter(
      initialLocation: '/rooms/$_roomId',
      routes: [
        GoRoute(
          path: '/rooms/:roomId',
          builder: (context, state) => const Chat(roomId: _roomId),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      ProviderScope(
        retry: (_, _) => null,
        overrides: [
          ...activeAccountOverrides(client),
          accountClientsProvider.overrideWithBuild((_, _) => [client]),
          myAssistantUserIdProvider(_me).overrideWith((ref) {
            lookups++;
            return assistant();
          }),
          driveConfigProvider.overrideWithValue(
            const DriveConfig(ssoUrl: '', ssoClientId: ''),
          ),
          getRecentReactionsUseCaseProvider.overrideWithValue(
            GetRecentReactionsUseCase(_NoRecentReactions()),
          ),
          scheduledMessageSourceProvider.overrideWithValue(
            FakeScheduledMessageSource(),
          ),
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
    await tester.pump(const Duration(seconds: 1));
  }

  Future<void> leaveTheApp(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 31));
  }

  Future<void> tapSend(WidgetTester tester) async {
    tester.state<ChatController>(find.byType(Chat)).onInputBarSubmitted();
    await tester.pump(const Duration(milliseconds: 200));
  }

  Future<void> settleSends(WidgetTester tester) async {
    await tester.runAsync(() async {});
    await tester.pump(const Duration(seconds: 1));
  }

  Future<void> send(WidgetTester tester, String text) async {
    await tester.enterText(find.byType(TextField), text);
    await tester.pump(const Duration(milliseconds: 200));
    await tapSend(tester);
    await settleSends(tester);
  }

  testWidgets('a command of my assistant goes out with "!" and names itself, '
      'without the invalid command dialog', (tester) async {
    await openChat(tester);

    await send(tester, '/status all of it');

    expect(find.text('Command invalid'), findsNothing);
    expect(room.events, [
      {
        'msgtype': 'm.text',
        'body': '!status all of it',
        'org.matrix.msc4332.command': {
          'syntax': 'status {detail}',
          'arguments': {'detail': 'all of it'},
        },
        'm.mentions': {
          'user_ids': [_bot],
        },
      },
    ]);
    await leaveTheApp(tester);
  });

  testWidgets('an unknown command still asks before it goes out', (
    tester,
  ) async {
    await openChat(tester);

    await send(tester, '/nope');

    expect(find.text('Command invalid'), findsOneWidget);
    expect(room.events, isEmpty);
    expect(room.typed, isEmpty);
    await tester.tap(_cancel);
    await tester.pump(const Duration(seconds: 1));
    await leaveTheApp(tester);
  });

  testWidgets('a built-in command wins over a bot command of the same name', (
    tester,
  ) async {
    await openChat(tester);

    await send(tester, '/me waves');

    expect(room.typed, ['/me waves']);
    expect(room.events, isEmpty);
    expect(lookups, 0);
    await leaveTheApp(tester);
  });

  testWidgets('the commands of a bot that is not my assistant are unknown', (
    tester,
  ) async {
    assistant = () async => '@helper:example.org';
    await openChat(tester);

    await send(tester, '/status');

    expect(find.text('Command invalid'), findsOneWidget);
    await tester.tap(_cancel);
    await tester.pump(const Duration(seconds: 1));
    await leaveTheApp(tester);
  });

  testWidgets('asks which assistant is mine once while the chat is open', (
    tester,
  ) async {
    await openChat(tester);

    await send(tester, '/status');
    await send(tester, '/status');

    expect(room.events, hasLength(2));
    expect(lookups, 1);
    await leaveTheApp(tester);
  });

  testWidgets('without a reachable assistant service, the bot named after me '
      'is the assistant', (tester) async {
    assistant = () async => throw const AssistantUnavailable();
    await openChat(tester);

    await send(tester, '/status');

    expect(room.events, hasLength(1));
    await leaveTheApp(tester);
  });

  testWidgets('a failed lookup is tried again at a later "/"', (tester) async {
    const helper = '@helper:example.org';
    room.setState(
      StrippedStateEvent(
        type: 'org.matrix.msc4332.commands',
        stateKey: helper,
        senderId: helper,
        content: {
          'commands': [
            {'syntax': 'summon'},
          ],
        },
      ),
    );
    room.setState(User(helper, membership: 'join', room: room));
    assistant = () async => throw const AssistantUnavailable();
    await openChat(tester);
    await tester.tap(find.byType(TextField));
    await tester.enterText(find.byType(TextField), '/');
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump(const Duration(milliseconds: 200));

    assistant = () async => helper;
    await tester.enterText(find.byType(TextField), '/summ');
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.text('/summon'), findsOneWidget);
    await leaveTheApp(tester);
  });

  testWidgets('a chat closed before the lookup fails raises nothing', (
    tester,
  ) async {
    final lookup = Completer<String?>();
    assistant = () => lookup.future;
    await openChat(tester);
    await send(tester, '/status');

    await leaveTheApp(tester);
    lookup.completeError(const AssistantUnavailable());
    await tester.pump(const Duration(seconds: 1));

    expect(tester.takeException(), isNull);
    expect(room.events, isEmpty);
  });

  testWidgets('a command too long for one message goes out as typed, in '
      'parts', (tester) async {
    await openChat(tester);

    await send(tester, '/status ${'a' * 5000}');
    await tester.pump(const Duration(seconds: 1));

    expect(find.text('Command invalid'), findsNothing);
    expect(room.events, isEmpty);
    expect(room.typed, hasLength(2));
    expect(room.typed.first, startsWith('/status aaa'));
    expect(room.typed.join(), '/status ${'a' * 5000}');
    await leaveTheApp(tester);
  });

  Event message(String eventId) => Event(
    type: EventTypes.Message,
    content: {'msgtype': MessageTypes.Text, 'body': eventId},
    eventId: eventId,
    senderId: _bot,
    originServerTs: DateTime.utc(2026, 12, 8),
    room: room,
  );

  testWidgets('a reply changed while the assistant is looked up does not move '
      'the command', (tester) async {
    final lookup = Completer<String?>();
    assistant = () => lookup.future;
    await openChat(tester);
    final chat = tester.state<ChatController>(find.byType(Chat));
    chat.replyAction(replyTo: message(r'$first'));
    await send(tester, '/status');

    final second = message(r'$second');
    chat.replyAction(replyTo: second);
    lookup.complete(null);
    await tester.pump(const Duration(seconds: 1));

    expect(room.replies, [r'$first']);
    expect(chat.replyEventNotifier.value, second);
    await leaveTheApp(tester);
  });

  testWidgets('a reply closed while the assistant is looked up stays on the '
      'command', (tester) async {
    final lookup = Completer<String?>();
    assistant = () => lookup.future;
    await openChat(tester);
    final chat = tester.state<ChatController>(find.byType(Chat));
    chat.replyAction(replyTo: message(r'$first'));
    await send(tester, '/status');

    chat.cancelReplyEventAction();
    lookup.complete(null);
    await tester.pump(const Duration(seconds: 1));

    expect(room.replies, [r'$first']);
    await leaveTheApp(tester);
  });

  testWidgets('a command still goes out when an edit starts while the '
      'assistant is looked up, and the edit stays', (tester) async {
    final lookup = Completer<String?>();
    assistant = () => lookup.future;
    await openChat(tester);
    await send(tester, '/status');

    final chat = tester.state<ChatController>(find.byType(Chat));
    chat.editAction(editEvent: message(r'$original'));
    lookup.complete(null);
    await tester.pump(const Duration(seconds: 1));

    expect(room.events.single['body'], '!status');
    expect(room.edits, [null]);
    expect(chat.editEventNotifier.value?.eventId, r'$original');
    expect(chat.sendController.text, r'$original');

    chat.cancelEditEventAction();
    expect(chat.sendController.text, isEmpty);
    await leaveTheApp(tester);
  });

  testWidgets('an edit goes out with its own text when another edit starts '
      'while the draft is removed', (tester) async {
    final store = SharedPreferencesStorePlatform.instance = _HeldPrefsStore();
    await openChat(tester);
    final chat = tester.state<ChatController>(find.byType(Chat));
    chat.editAction(editEvent: message(r'$first'));
    chat.sendController.text = 'first, edited';

    await tapSend(tester);
    chat.editAction(editEvent: message(r'$second'));
    store.removal.complete();
    await tester.pump(const Duration(seconds: 1));

    expect(room.typed, ['first, edited']);
    expect(room.edits, [r'$first']);
    expect(chat.editEventNotifier.value?.eventId, r'$second');
    expect(chat.sendController.text, r'$second');
    await leaveTheApp(tester);
  });

  Event captionEdit(String fileId, String caption) => Event(
    type: EventTypes.Message,
    content: {
      'msgtype': MessageTypes.Text,
      'body': '* $caption',
      'm.new_content': {'msgtype': MessageTypes.Text, 'body': caption},
      'm.relates_to': {'rel_type': RelationshipTypes.edit, 'event_id': fileId},
    },
    eventId: r'$edit',
    senderId: _bot,
    originServerTs: DateTime.utc(2026, 12, 9),
    room: room,
  );

  Event fileReply() => Event(
    type: EventTypes.Message,
    content: {
      'msgtype': MessageTypes.File,
      'body': '',
      'filename': 'Report.pdf',
      'm.relates_to': {
        'm.in_reply_to': {'event_id': r'$question'},
      },
    },
    eventId: r'$file',
    senderId: _bot,
    originServerTs: DateTime.utc(2026, 12, 8),
    room: room,
  );

  testWidgets('editing a file again starts from its latest caption', (
    tester,
  ) async {
    await openChat(tester);
    final chat = tester.state<ChatController>(find.byType(Chat));
    chat.timeline!.addAggregatedEvent(captionEdit(r'$file', 'New caption'));

    chat.editAction(editEvent: fileReply());

    expect(chat.sendController.text, 'New caption');
    await leaveTheApp(tester);
  });

  for (final (msgtype, body) in [
    (MessageTypes.File, ''),
    (MessageTypes.File, 'Report.pdf'),
    (MessageTypes.Image, ''),
    (MessageTypes.Video, ''),
  ]) {
    testWidgets('editing a $msgtype whose caption was removed starts empty '
        '(body: "$body")', (tester) async {
      await openChat(tester);
      final chat = tester.state<ChatController>(find.byType(Chat));
      final media = Event(
        type: EventTypes.Message,
        content: {
          'msgtype': msgtype,
          'body': 'Old caption',
          'filename': 'Report.pdf',
        },
        eventId: r'$file',
        senderId: _bot,
        originServerTs: DateTime.utc(2026, 12, 8),
        room: room,
      );
      chat.timeline!.addAggregatedEvent(
        captionEdit(r'$file', body)
          ..content['m.new_content'] = {
            'msgtype': msgtype,
            'body': body,
            'filename': 'Report.pdf',
          },
      );

      chat.editAction(editEvent: media);

      expect(chat.sendController.text, isEmpty);
      await leaveTheApp(tester);
    });
  }

  testWidgets('editing a file while the timeline is reloaded starts from the '
      'caption it has', (tester) async {
    await openChat(tester);
    final chat = tester.state<ChatController>(find.byType(Chat));
    chat.timeline = null;

    chat.editAction(editEvent: fileReply());

    expect(chat.sendController.text, isEmpty);
    expect(tester.takeException(), isNull);
    await leaveTheApp(tester);
  });

  testWidgets('text typed while the draft is removed stays in the composer', (
    tester,
  ) async {
    final store = SharedPreferencesStorePlatform.instance = _HeldPrefsStore();
    await openChat(tester);
    final chat = tester.state<ChatController>(find.byType(Chat));
    chat.sendController.text = 'hello';

    await tapSend(tester);
    chat.sendController.text = 'next message';
    store.removal.complete();
    await tester.pump(const Duration(seconds: 1));

    expect(room.typed, ['hello']);
    expect(chat.sendController.text, 'next message');
    await leaveTheApp(tester);
  });

  testWidgets('send tapped twice while the draft is removed sends once', (
    tester,
  ) async {
    final store = SharedPreferencesStorePlatform.instance = _HeldPrefsStore();
    await openChat(tester);
    tester.state<ChatController>(find.byType(Chat)).sendController.text =
        'hello';

    await tapSend(tester);
    await tapSend(tester);
    store.removal.complete();
    await tester.pump(const Duration(seconds: 1));
    await settleSends(tester);

    expect(room.typed, ['hello']);
    await leaveTheApp(tester);
  });

  testWidgets('send tapped twice then a text typed while the draft is removed '
      'sends once', (tester) async {
    final store = SharedPreferencesStorePlatform.instance = _HeldPrefsStore();
    await openChat(tester);
    final chat = tester.state<ChatController>(find.byType(Chat));
    chat.sendController.text = 'hello';

    await tapSend(tester);
    await tapSend(tester);
    chat.sendController.text = 'next message';
    store.removal.complete();
    await tester.pump(const Duration(seconds: 1));
    await settleSends(tester);

    expect(room.typed, ['hello']);
    expect(chat.sendController.text, 'next message');
    await leaveTheApp(tester);
  });

  testWidgets('a command still goes out when its second tap is dropped', (
    tester,
  ) async {
    final store = SharedPreferencesStorePlatform.instance = _HeldPrefsStore();
    await openChat(tester);
    final chat = tester.state<ChatController>(find.byType(Chat));
    chat.sendController.text = '/status';
    await tapSend(tester);

    room.loadGate = Completer<void>();
    await tapSend(tester);
    chat.sendController.text = 'next message';
    store.removal.complete();
    await tester.pump(const Duration(milliseconds: 200));
    room.loadGate!.complete();
    await tester.pump(const Duration(seconds: 1));

    expect(room.events.single['body'], '!status');
    expect(chat.sendController.text, 'next message');
    await leaveTheApp(tester);
  });

  testWidgets('two messages edited to the same text while the draft is removed '
      'are both edited', (tester) async {
    final store = SharedPreferencesStorePlatform.instance = _HeldPrefsStore();
    await openChat(tester);
    final chat = tester.state<ChatController>(find.byType(Chat));
    for (final id in [r'$first', r'$second']) {
      chat.editAction(editEvent: message(id));
      chat.sendController.text = 'fixed';
      await tapSend(tester);
    }
    store.removal.complete();
    await tester.pump(const Duration(seconds: 1));
    await settleSends(tester);

    expect(room.edits, [r'$first', r'$second']);
    await leaveTheApp(tester);
  });

  testWidgets('two messages sent while the draft is removed both go out', (
    tester,
  ) async {
    final store = SharedPreferencesStorePlatform.instance = _HeldPrefsStore();
    await openChat(tester);
    final chat = tester.state<ChatController>(find.byType(Chat));
    chat.sendController.text = 'hello';
    await tapSend(tester);
    chat.sendController.text = 'next message';
    await tapSend(tester);
    store.removal.complete();
    await tester.pump(const Duration(seconds: 1));
    await settleSends(tester);

    expect(room.typed, ['hello', 'next message']);
    await leaveTheApp(tester);
  });

  testWidgets('a chat closed while the draft is removed still sends its text', (
    tester,
  ) async {
    final store = SharedPreferencesStorePlatform.instance = _HeldPrefsStore();
    await openChat(tester);
    tester.state<ChatController>(find.byType(Chat)).sendController.text =
        'hello';

    await tapSend(tester);
    await leaveTheApp(tester);
    store.removal.complete();
    await tester.pump(const Duration(seconds: 1));

    expect(tester.takeException(), isNull);
    expect(room.typed, ['hello']);
  });

  testWidgets('a reply is closed once its command is sent', (tester) async {
    await openChat(tester);
    final chat = tester.state<ChatController>(find.byType(Chat));
    chat.replyAction(replyTo: message(r'$first'));

    await send(tester, '/status');

    expect(room.replies, [r'$first']);
    expect(chat.replyEventNotifier.value, isNull);
    await leaveTheApp(tester);
  });

  testWidgets('another message is sent while an assistant is looked up', (
    tester,
  ) async {
    assistant = () => Completer<String?>().future;
    await openChat(tester);
    await send(tester, '/status');

    await send(tester, 'hello');

    expect(room.typed, ['hello']);
    await leaveTheApp(tester);
  });

  testWidgets('send tapped twice while the assistant is looked up sends once', (
    tester,
  ) async {
    final lookup = Completer<String?>();
    assistant = () => lookup.future;
    await openChat(tester);

    await send(tester, '/status');
    await tapSend(tester);
    lookup.complete(null);
    await tester.pump(const Duration(seconds: 1));
    await settleSends(tester);

    expect(room.events, hasLength(1));
    await leaveTheApp(tester);
  });

  testWidgets('a text changed while the assistant is looked up is not sent', (
    tester,
  ) async {
    final lookup = Completer<String?>();
    assistant = () => lookup.future;
    await openChat(tester);

    await send(tester, '/status');
    await tester.enterText(find.byType(TextField), '/status of the build');
    lookup.complete(null);
    await tester.pump(const Duration(seconds: 1));

    expect(room.events, isEmpty);
    expect(find.text('/status of the build'), findsOneWidget);
    await leaveTheApp(tester);
  });

  testWidgets('a lookup that does not answer holds the command a few seconds '
      'at most', (tester) async {
    assistant = () => Completer<String?>().future;
    await openChat(tester);

    await send(tester, '/status');
    expect(room.events, isEmpty);
    await tester.pump(const Duration(seconds: 3));
    await tester.pump(const Duration(milliseconds: 200));

    expect(room.events.single['body'], '!status');
    await leaveTheApp(tester);
  });

  testWidgets('a keyboard closed while the assistant is looked up stays '
      'closed', (tester) async {
    PlatformInfos.isTestingForIOS = true;
    addTearDown(() => PlatformInfos.isTestingForIOS = false);
    final lookup = Completer<String?>();
    assistant = () => lookup.future;
    await openChat(tester);
    await send(tester, '/status');
    final chat = tester.state<ChatController>(find.byType(Chat));
    expect(chat.inputFocus.hasFocus, isTrue);

    chat.inputFocus.unfocus();
    await tester.pump();
    lookup.complete(null);
    await tester.pump(const Duration(seconds: 1));

    expect(room.events, hasLength(1));
    expect(chat.inputFocus.hasFocus, isFalse);
    await leaveTheApp(tester);
  });

  testWidgets('a message sent keeps the keyboard, after the invalid command '
      'dialog too', (tester) async {
    await openChat(tester);
    final chat = tester.state<ChatController>(find.byType(Chat));

    await send(tester, 'hello');
    expect(chat.inputFocus.hasFocus, isTrue);

    await send(tester, '/nope');
    await tester.tap(
      find.textContaining(RegExp('^send as text\$', caseSensitive: false)),
    );
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));

    expect(room.typed, ['hello', '/nope']);
    expect(chat.inputFocus.hasFocus, isTrue);
    await leaveTheApp(tester);
  });

  testWidgets('a chat closed while the assistant is looked up sends nothing', (
    tester,
  ) async {
    final lookup = Completer<String?>();
    assistant = () => lookup.future;
    await openChat(tester);
    await send(tester, '/status');

    await leaveTheApp(tester);
    lookup.complete(null);
    await tester.pump(const Duration(seconds: 1));

    expect(tester.takeException(), isNull);
    expect(room.events, isEmpty);
  });

  testWidgets('a chat closed while the room loads asks nothing', (
    tester,
  ) async {
    await openChat(tester);
    final gate = room.loadGate = Completer<void>();
    await send(tester, '/status');

    await leaveTheApp(tester);
    gate.complete();
    await tester.pump(const Duration(seconds: 1));

    expect(tester.takeException(), isNull);
    expect(lookups, 0);
    expect(room.events, isEmpty);
  });

  testWidgets('a plain message asks nothing about bots', (tester) async {
    await openChat(tester);

    await send(tester, 'hello');

    expect(room.typed, ['hello']);
    expect(lookups, 0);
    await leaveTheApp(tester);
  });

  testWidgets('an edit runs no bot command', (tester) async {
    await openChat(tester);
    tester
        .state<ChatController>(find.byType(Chat))
        .editEventNotifier
        .value = Event(
      type: EventTypes.Message,
      content: {'msgtype': MessageTypes.Text, 'body': 'before'},
      eventId: r'$original',
      senderId: _me,
      originServerTs: DateTime.utc(2026, 12, 8),
      room: room,
    );

    await send(tester, '/status');

    expect(find.text('Command invalid'), findsOneWidget);
    await tester.tap(_cancel);
    await tester.pump(const Duration(seconds: 1));
    await leaveTheApp(tester);
  });

  testWidgets('"/" in the composer offers the commands of my assistant', (
    tester,
  ) async {
    await openChat(tester);

    await tester.tap(find.byType(TextField));
    await tester.enterText(find.byType(TextField), '/sta');
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.text('/status'), findsOneWidget);
    await leaveTheApp(tester);
  });
}
