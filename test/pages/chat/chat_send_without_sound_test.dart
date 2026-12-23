import 'dart:async';
import 'dart:io';
import 'dart:typed_data' show Uint8List;

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/cupertino.dart' show CupertinoActivityIndicator;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart'
    show EventChannel, MethodChannel, PlatformException;
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderScope;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
// ignore: depend_on_referenced_packages
import 'package:image_picker_platform_interface/image_picker_platform_interface.dart';
import 'package:just_audio/just_audio.dart';
import 'package:matrix/matrix.dart';
import 'package:matrix/src/models/timeline_chunk.dart';
// ignore: depend_on_referenced_packages
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:provider/provider.dart' show Provider;
import 'package:shared_preferences/shared_preferences.dart';
// ignore: depend_on_referenced_packages
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';
import 'package:record/record.dart';
import 'package:twake_chat/widgets/twake_components/twake_icon_button.dart';
import 'package:twake_chat/domain/model/room/room_extension.dart';
import 'package:twake_chat/generated/assets.gen.dart';
import 'package:twake_chat/config/app_config.dart';
import 'package:twake_chat/config/themes.dart';
import 'package:twake_chat/data/scheduled_message/datasources_impl/scheduled_message_source.provider.dart';
import 'package:twake_chat/di/global/get_it_initializer.dart';
import 'package:twake_chat/domain/scheduled_message/entities/scheduled_message.dart';
import 'package:twake_chat/domain/scheduled_message/exceptions/scheduled_message_exception.dart';
import 'package:twake_chat/domain/usecase/room/chat_get_pinned_events_interactor.dart';
import 'package:twake_chat/domain/usecase/room/delete_event_interactor.dart';
import 'package:twake_chat/domain/usecase/room/report_content_interactor.dart';
import 'package:twake_chat/domain/usecase/room/unblock_user_interactor.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/chat/chat.dart';
import 'package:twake_chat/pages/chat/chat_actions.dart';
import 'package:twake_chat/pages/chat/chat_input_row_send_btn.dart';
import 'package:twake_chat/pages/chat/chat_pinned_events/pinned_events_controller.dart';
import 'package:twake_chat/pages/chat/events/audio_message/audio_player_widget.dart';
import 'package:twake_chat/pages/chat/scheduled_messages/scheduled_messages_view.dart';
import 'package:twake_chat/pages/chat/send_menu_action.dart';
import 'package:twake_chat/utils/room_draft_storage.dart';
import 'package:twake_chat/presentation/mixins/audio_mixin.dart';
import 'package:twake_chat/providers/active_matrix_client_provider.dart';
import 'package:twake_chat/utils/manager/upload_manager/upload_manager.dart';
import 'package:twake_chat/utils/network_connection_service.dart';
import 'package:twake_chat/utils/permission_service.dart';
import 'package:twake_chat/utils/platform_infos.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';
import 'package:twake_chat/utils/search/search_engine.dart';
import 'package:twake_chat/widgets/context_menu/twake_context_menu.dart';
import 'package:twake_chat/widgets/matrix.dart';
import 'package:twake_chat/widgets/twake_app.dart';
import 'package:visibility_detector/visibility_detector.dart';

import '../../domain/scheduled_message/usecases/fake_scheduled_message_source.dart';
import '../../fake_record_platform.dart';
import '../../lenient_database.dart';

const _roomId = '!room:example.org';
const _me = '@alice:example.org';
const _label = 'Send without sound';
const _scheduleLabel = 'Schedule message';

class _Client extends Client {
  _Client()
    : super(
        'chat-send-without-sound-test',
        httpClient: FakeMatrixApi(),
        database: LenientDatabase(),
      );

  late final _Room room = _Room(this);

  @override
  String? get userID => _me;

  @override
  Room? getRoomById(String id) => id == _roomId ? room : null;

  final sentContents = <Map<String, Object?>>[];

  @override
  Future<String> sendMessage(
    String roomId,
    String eventType,
    String txnId,
    Map<String, Object?> body,
  ) async {
    sentContents.add(body);
    return '\$sent$txnId';
  }
}

class _Room extends Room {
  _Room(Client client)
    : super(id: _roomId, client: client, membership: Membership.join);

  @override
  Future<void> setTyping(bool isTyping, {int? timeout}) async {}

  late final messages = [_message(this, r'$first', 'Hello')];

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
    chunk: TimelineChunk(events: messages),
    onChange: onChange,
    onRemove: onRemove,
    onInsert: onInsert,
    onNewEvent: onNewEvent,
    onUpdate: onUpdate,
  );
}

Event _message(
  Room room,
  String id,
  String body, {
  Map<String, Object?> relation = const {},
}) => Event(
  content: {'body': body, 'msgtype': MessageTypes.Text, ...relation},
  type: EventTypes.Message,
  eventId: id,
  senderId: '@bob:example.org',
  originServerTs: DateTime(2026, 11, 27),
  room: room,
);

class _FakeMatrix extends Fake implements MatrixState {
  _FakeMatrix(this.client);

  @override
  final Client client;

  @override
  List<Client> get currentClients => [client];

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

class _PrefsStoreFailingFirstRemove extends InMemorySharedPreferencesStore {
  _PrefsStoreFailingFirstRemove(this._error) : super.empty();

  final Object _error;
  bool _failed = false;

  bool get removalFailed => _failed;

  @override
  Future<bool> remove(String key) async {
    if (_failed) return super.remove(key);
    _failed = true;
    throw _error;
  }
}

class _PrefsStoreGatedRemove extends InMemorySharedPreferencesStore {
  _PrefsStoreGatedRemove() : super.empty();

  final gate = Completer<void>();

  @override
  Future<bool> remove(String key) async {
    await gate.future;
    return super.remove(key);
  }
}

class _CountingTmpPaths extends PathProviderPlatform {
  int asked = 0;

  @override
  Future<String?> getTemporaryPath() {
    asked++;
    return Completer<String?>().future;
  }
}

class _CountingImagePicker extends ImagePickerPlatform {
  int opened = 0;

  @override
  Future<List<XFile>> getMedia({required MediaOptions options}) async {
    opened++;
    return const [];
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

void main() {
  late _Client client;
  late _Room room;
  late FakeScheduledMessageSource scheduled;
  late Client activeClient;
  late ValueNotifier<bool> chatShown;

  setUp(() {
    scheduled = FakeScheduledMessageSource();
    chatShown = ValueNotifier(true);
    SharedPreferences.setMockInitialValues({});
    VisibilityDetectorController.instance.updateInterval = Duration.zero;
    final threadsEnabled = AppConfig.threadsEnabled;
    AppConfig.threadsEnabled = true;
    PlatformInfos.isTestingForIOS = true;
    WidgetController.hitTestWarningShouldBeFatal = true;
    addTearDown(() {
      WidgetController.hitTestWarningShouldBeFatal = false;
      AppConfig.threadsEnabled = threadsEnabled;
      PlatformInfos.isTestingForIOS = false;
    });
    getIt
      ..registerSingleton(ResponsiveUtils())
      ..registerSingleton(NetworkConnectionService(_OnlineConnectivity()))
      ..registerFactory(ChatGetPinnedEventsInteractor.new)
      ..registerFactory(PinnedEventsController.new)
      ..registerFactory(DeleteEventInteractor.new)
      ..registerFactory(UnblockUserInteractor.new)
      ..registerFactory(ReportContentInteractor.new)
      ..registerSingleton<UploadManager>(_NoUploads())
      ..registerSingleton(const SearchEngine());
    client = _Client();
    activeClient = client;
    room = client.room;
  });

  tearDown(() async {
    await getIt.reset();
  });

  Future<void> openChat(WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final router = GoRouter(
      navigatorKey: TwakeApp.routerKey = GlobalKey<NavigatorState>(),
      routes: [
        GoRoute(
          path: '/',
          builder: (_, _) => ValueListenableBuilder(
            valueListenable: chatShown,
            builder: (_, shown, _) =>
                shown ? const Chat(roomId: _roomId) : const SizedBox(),
          ),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      ProviderScope(
        retry: (_, _) => null,
        overrides: [
          activeMatrixClientProvider.overrideWith((_) => activeClient),
          scheduledMessageSourceProvider.overrideWithValue(scheduled),
        ],
        child: Provider<MatrixState>.value(
          value: _FakeMatrix(client),
          child: Builder(
            builder: (context) => MaterialApp.router(
              routerConfig: router,
              locale: const Locale('en'),
              theme: TwakeThemes.buildTheme(context, Brightness.light),
              localizationsDelegates: L10n.localizationsDelegates,
              supportedLocales: L10n.supportedLocales,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    ScaffoldMessenger.of(tester.element(find.byType(Chat))).clearSnackBars();
    await tester.pumpAndSettle();
    scheduled.calls.clear();
  }

  ChatController chat(WidgetTester tester) =>
      tester.state<ChatController>(find.byType(Chat));

  final sendButton = find.descendant(
    of: find.byType(ChatInputRowSendBtn),
    matching: find.byType(InkWell),
  );

  final sendSpinner = find.descendant(
    of: find.byType(ChatInputRowSendBtn),
    matching: find.byType(CupertinoActivityIndicator),
  );

  Future<void> type(WidgetTester tester, String text) async {
    await tester.enterText(find.byType(TextField), text);
    await tester.pump();
  }

  Future<void> longPressSend(WidgetTester tester) async {
    await tester.longPress(sendButton);
    await tester.pumpAndSettle();
  }

  Future<void> settleSend(WidgetTester tester) async {
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
  }

  Future<void> leaveTheApp(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 31));
  }

  testWidgets('a long press on Send offers to send without sound, which sends '
      'the same text with the silent key', (tester) async {
    await openChat(tester);
    await type(tester, 'hello');

    await longPressSend(tester);
    await tester.tap(find.text(_label));
    await settleSend(tester);

    expect(client.sentContents, [
      {
        'app.twake.chat.silent': true,
        'msgtype': MessageTypes.Text,
        'body': 'hello',
      },
    ]);
    expect(chat(tester).sendController.text, isEmpty);
    await leaveTheApp(tester);
  });

  testWidgets('a tap on Send sends without the silent key', (tester) async {
    await openChat(tester);
    await type(tester, 'hello');

    await tester.tap(sendButton);
    await settleSend(tester);

    expect(client.sentContents.single['body'], 'hello');
    expect(
      client.sentContents.single,
      isNot(contains('app.twake.chat.silent')),
    );
    await leaveTheApp(tester);
  });

  testWidgets('closing the menu sends nothing and keeps the text', (
    tester,
  ) async {
    await openChat(tester);
    await type(tester, 'hello');
    await longPressSend(tester);

    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();

    expect(find.text(_label), findsNothing);
    expect(client.sentContents, isEmpty);
    expect(chat(tester).sendController.text, 'hello');
    await leaveTheApp(tester);
  });

  testWidgets('it is not offered while editing a message', (tester) async {
    await openChat(tester);
    chat(tester).editEventNotifier.value = room.messages.first;
    await type(tester, 'hello');

    await longPressSend(tester);

    expect(find.text(_label), findsNothing);
    expect(find.byType(TwakeContextMenu), findsNothing);
    await leaveTheApp(tester);
  });

  testWidgets('it is not offered for a reply to a message of a thread', (
    tester,
  ) async {
    await openChat(tester);
    chat(tester).replyEventNotifier.value = _message(
      room,
      r'$inThread',
      'in a thread',
      relation: const {
        'm.relates_to': {
          'rel_type': RelationshipTypes.thread,
          'event_id': r'$first',
        },
      },
    );
    await type(tester, 'hello');

    await longPressSend(tester);

    expect(find.text(_label), findsNothing);
    await leaveTheApp(tester);
  });

  testWidgets('it is offered for a reply to a message of the room', (
    tester,
  ) async {
    await openChat(tester);
    chat(tester).replyEventNotifier.value = room.messages.first;
    await type(tester, 'hello');

    await longPressSend(tester);

    expect(find.text(_label), findsOneWidget);
    await leaveTheApp(tester);
  });

  testWidgets('it is not offered for a command, which cannot carry the key', (
    tester,
  ) async {
    await openChat(tester);
    await type(tester, '/me waves');

    await longPressSend(tester);

    expect(find.text(_label), findsNothing);
    await leaveTheApp(tester);
  });

  testWidgets('it is not offered outside Android and iOS', (tester) async {
    PlatformInfos.isTestingForIOS = false;
    await openChat(tester);
    await type(tester, 'hello');

    await longPressSend(tester);

    expect(find.text(_label), findsNothing);
    await leaveTheApp(tester);
  });

  Future<void> pickScheduleTime(WidgetTester tester) async {
    await tester.tap(find.text(_scheduleLabel));
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
  }

  Future<void> startScheduling(WidgetTester tester) async {
    await tester.tap(find.text(_scheduleLabel));
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK'));
    await tester.pump(const Duration(milliseconds: 300));
  }

  group('Scheduled messages button', () {
    final button = find.byTooltip('Scheduled messages');
    final one = ScheduledMessage(
      id: 'a',
      roomId: _roomId,
      text: 'later',
      sendAt: DateTime(2030, 1, 2, 10),
      content: const {},
    );

    void deliver({
      EventUpdateType type = EventUpdateType.timeline,
      String sender = _me,
    }) => client.onEvent.add(
      EventUpdate(
        roomID: _roomId,
        type: type,
        content: {
          'type': EventTypes.Message,
          'event_id': r'$delivered',
          'sender': sender,
          'origin_server_ts': 0,
          'content': {'msgtype': MessageTypes.Text, 'body': 'later'},
        },
      ),
    );

    testWidgets('is hidden while the room has no scheduled message', (
      tester,
    ) async {
      await openChat(tester);

      expect(button, findsNothing);
      await leaveTheApp(tester);
    });

    testWidgets('is hidden when the server does not support delayed events', (
      tester,
    ) async {
      scheduled
        ..supported = false
        ..messages = [one];
      await openChat(tester);

      expect(button, findsNothing);
      await leaveTheApp(tester);
    });

    testWidgets('leaves room for the microphone until a text is typed', (
      tester,
    ) async {
      scheduled.messages = [one];
      await openChat(tester);
      final withMicrophone = tester.getCenter(button).dx;

      await type(tester, 'hello');

      expect(button, findsOneWidget);
      expect(tester.getCenter(button).dx, greaterThan(withMicrophone));
      await leaveTheApp(tester);
    });

    testWidgets('opens the list of the room, read again', (tester) async {
      scheduled.messages = [one];
      await openChat(tester);

      await tester.tap(button);
      await tester.pumpAndSettle();

      expect(find.byType(ScheduledMessagesView), findsOneWidget);
      expect(find.text('later'), findsOneWidget);
      expect(scheduled.calls, ['list $_roomId']);
      await leaveTheApp(tester);
    });

    testWidgets('opens the list once on a double tap', (tester) async {
      scheduled.messages = [one];
      await openChat(tester);

      await tester.tap(button);
      await tester.pump(const Duration(milliseconds: 100));
      await tester.tap(button, warnIfMissed: false);
      await tester.pumpAndSettle();

      expect(
        find.byType(ScheduledMessagesView, skipOffstage: false),
        findsOneWidget,
      );
      expect(scheduled.calls, ['list $_roomId']);
      await leaveTheApp(tester);
    });

    testWidgets('leaves with an account switch, and opens nothing then', (
      tester,
    ) async {
      scheduled.messages = [one];
      await openChat(tester);
      expect(button, findsOneWidget);

      activeClient = _Client();
      ProviderScope.containerOf(
        tester.element(find.byType(Chat)),
      ).invalidate(activeMatrixClientProvider);
      await tester.pumpAndSettle();
      expect(button, findsNothing);
      chat(tester).openScheduledMessages();
      await tester.pumpAndSettle();

      expect(
        find.byType(ScheduledMessagesView, skipOffstage: false),
        findsNothing,
      );
      await leaveTheApp(tester);
    });

    testWidgets('appears once a message is scheduled', (tester) async {
      await openChat(tester);
      await type(tester, 'hello');
      await longPressSend(tester);
      await tester.tap(find.text(_scheduleLabel));
      await tester.pumpAndSettle();
      scheduled.messages = [one];

      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('OK'));
      await settleSend(tester);

      expect(button, findsOneWidget);
      await leaveTheApp(tester);
    });

    testWidgets('leaves, and the list with it, when the message arrives', (
      tester,
    ) async {
      scheduled.messages = [one];
      await openChat(tester);
      scheduled.messages = const [];

      deliver();
      await tester.pumpAndSettle();

      expect(button, findsNothing);
      expect(scheduled.calls, ['list $_roomId']);
      await leaveTheApp(tester);
    });

    testWidgets('appears on a message after a failed first read', (
      tester,
    ) async {
      scheduled.listError = const ScheduledMessageRequestFailed();
      await openChat(tester);
      expect(button, findsNothing);
      scheduled
        ..listError = null
        ..messages = [one];

      deliver();
      await tester.pumpAndSettle();

      expect(button, findsOneWidget);
      await leaveTheApp(tester);
    });

    testWidgets('reads again on a message that arrives during the first '
        'read', (tester) async {
      scheduled
        ..listGate = Completer<void>()
        ..messages = [one];
      await openChat(tester);
      scheduled.messages = const [];

      deliver();
      scheduled.listGate!.complete();
      await tester.pumpAndSettle();

      expect(button, findsNothing);
      await leaveTheApp(tester);
    });

    testWidgets('reads once more, not once per message, after a burst during '
        'a read', (tester) async {
      scheduled
        ..listGate = Completer<void>()
        ..messages = [one];
      await openChat(tester);

      for (var i = 0; i < 5; i++) {
        deliver();
      }
      await tester.pump();
      expect(scheduled.calls, isEmpty);
      scheduled.listGate!.complete();
      await tester.pumpAndSettle();

      expect(scheduled.calls, ['list $_roomId']);
      await leaveTheApp(tester);
    });

    testWidgets('reads nothing more once the chat is gone during a read', (
      tester,
    ) async {
      scheduled
        ..listGate = Completer<void>()
        ..messages = [one];
      await openChat(tester);
      deliver();
      await tester.pump();

      chatShown.value = false;
      await tester.pumpAndSettle();
      scheduled.listGate!.complete();
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(scheduled.calls, isEmpty);
      await leaveTheApp(tester);
    });

    for (final type in [EventUpdateType.state, EventUpdateType.history]) {
      testWidgets('reads nothing on a ${type.name} update', (tester) async {
        scheduled.messages = [one];
        await openChat(tester);

        deliver(type: type);
        await tester.pumpAndSettle();

        expect(scheduled.calls, isEmpty);
        await leaveTheApp(tester);
      });
    }

    testWidgets('reads nothing on a message of another member', (tester) async {
      scheduled.messages = [one];
      await openChat(tester);

      deliver(sender: '@bob:example.org');
      await tester.pumpAndSettle();

      expect(scheduled.calls, isEmpty);
      await leaveTheApp(tester);
    });

    testWidgets('opens nothing once the room is gone', (tester) async {
      scheduled.messages = [one];
      await openChat(tester);

      chat(tester)
        ..room = null
        ..openScheduledMessages();
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(
        find.byType(ScheduledMessagesView, skipOffstage: false),
        findsNothing,
      );
      await leaveTheApp(tester);
    });

    testWidgets('asks nothing on a message once the room is of another '
        'account', (tester) async {
      scheduled.messages = [one];
      await openChat(tester);
      activeClient = _Client();
      ProviderScope.containerOf(
        tester.element(find.byType(Chat)),
      ).invalidate(activeMatrixClientProvider);
      await tester.pumpAndSettle();
      scheduled.calls.clear();

      deliver();
      await tester.pumpAndSettle();

      expect(scheduled.calls, isEmpty);
      await leaveTheApp(tester);
    });

    testWidgets('asks nothing on our message once the room is of another '
        'account, even with the list open', (tester) async {
      scheduled.messages = [one];
      await openChat(tester);
      await tester.tap(button);
      await tester.pumpAndSettle();
      activeClient = _Client();
      ProviderScope.containerOf(
        tester.element(find.byType(Chat, skipOffstage: false)),
      ).invalidate(activeMatrixClientProvider);
      await tester.pumpAndSettle();
      scheduled.calls.clear();

      deliver();
      await tester.pumpAndSettle();

      expect(scheduled.calls, isEmpty);
      await leaveTheApp(tester);
    });

    testWidgets('asks nothing on our message where the button is not shown', (
      tester,
    ) async {
      PlatformInfos.isTestingForIOS = false;
      scheduled.messages = [one];
      await openChat(tester);

      deliver();
      await tester.pumpAndSettle();

      expect(scheduled.calls, isEmpty);
      await leaveTheApp(tester);
    });

    testWidgets('asks nothing on a message while none is scheduled', (
      tester,
    ) async {
      await openChat(tester);

      deliver();
      await tester.pumpAndSettle();

      expect(scheduled.calls, isEmpty);
      await leaveTheApp(tester);
    });
  });

  group('Schedule message', () {
    testWidgets('a long press on Send offers it, and a picked time schedules '
        'the text instead of sending it', (tester) async {
      await openChat(tester);
      await type(tester, 'hello');

      await longPressSend(tester);
      await pickScheduleTime(tester);

      expect(scheduled.calls, ['schedule hello null', 'list $_roomId']);
      expect(client.sentContents, isEmpty);
      expect(chat(tester).sendController.text, isEmpty);
      expect(find.text('Message scheduled'), findsOneWidget);
      await leaveTheApp(tester);
    });

    testWidgets('a reply is scheduled as a reply to the same message', (
      tester,
    ) async {
      await openChat(tester);
      chat(tester).replyEventNotifier.value = room.messages.first;
      await type(tester, 'hello');

      await longPressSend(tester);
      await pickScheduleTime(tester);

      expect(scheduled.calls, [r'schedule hello $first', 'list $_roomId']);
      expect(chat(tester).replyEventNotifier.value, isNull);
      await leaveTheApp(tester);
    });

    testWidgets('dismissing the date picker schedules nothing and keeps the '
        'text', (tester) async {
      await openChat(tester);
      await type(tester, 'hello');

      await longPressSend(tester);
      await tester.tap(find.text(_scheduleLabel));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      expect(scheduled.calls, isEmpty);
      expect(chat(tester).sendController.text, 'hello');
      await leaveTheApp(tester);
    });

    testWidgets('a refusal keeps the text and says why', (tester) async {
      scheduled.scheduleError = const ScheduledMessageLimitReached();
      await openChat(tester);
      await type(tester, 'hello');

      await longPressSend(tester);
      await pickScheduleTime(tester);

      expect(
        find.text(
          'You have too many scheduled messages. Cancel one and try again.',
        ),
        findsOneWidget,
      );
      expect(chat(tester).sendController.text, 'hello');
      final checksBefore = scheduled.supportChecks;
      chat(tester).sendMenuActions();
      expect(scheduled.supportChecks, checksBefore);
      await leaveTheApp(tester);
    });

    testWidgets('it is hidden when the server does not support it', (
      tester,
    ) async {
      scheduled.supported = false;
      await openChat(tester);
      await type(tester, 'hello');

      await longPressSend(tester);

      expect(find.text(_label), findsOneWidget);
      expect(find.text(_scheduleLabel), findsNothing);
      await leaveTheApp(tester);
    });

    testWidgets('it is hidden once the room is encrypted', (tester) async {
      await openChat(tester);
      await type(tester, 'hello');
      expect(
        chat(tester).sendMenuActions(),
        contains(SendMenuAction.scheduleMessage),
      );

      room.states[EventTypes.Encryption] = {
        '': StrippedStateEvent(
          type: EventTypes.Encryption,
          content: {'algorithm': 'm.megolm.v1.aes-sha2'},
          senderId: _me,
          stateKey: '',
        ),
      };

      expect(chat(tester).sendMenuActions(), [SendMenuAction.sendWithoutSound]);
      await leaveTheApp(tester);
    });

    testWidgets('a second tap or menu pick while it is scheduling does '
        'nothing', (tester) async {
      scheduled.scheduleGate = Completer<void>();
      await openChat(tester);
      await type(tester, 'hello');
      await longPressSend(tester);
      await startScheduling(tester);

      expect(sendSpinner, findsOneWidget);
      expect(sendButton, findsNothing);
      chat(tester).onInputBarSubmitted();
      chat(tester).onSendMenuAction(SendMenuAction.scheduleMessage);
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('OK'), findsNothing);
      expect(client.sentContents, isEmpty);
      expect(scheduled.calls, ['schedule hello null']);

      scheduled.scheduleGate!.complete();
      await settleSend(tester);

      expect(sendSpinner, findsNothing);
      expect(scheduled.calls, ['schedule hello null', 'list $_roomId']);
      expect(chat(tester).sendController.text, isEmpty);
      await leaveTheApp(tester);
    });

    testWidgets('a very long message is refused before any picker opens', (
      tester,
    ) async {
      await openChat(tester);
      await type(tester, 'a' * (AppConfig.maxMessageLength + 1));

      await longPressSend(tester);
      await tester.tap(find.text(_scheduleLabel));
      await tester.pumpAndSettle();

      expect(find.text('OK'), findsNothing);
      expect(
        find.text('This message is too long to schedule.'),
        findsOneWidget,
      );
      expect(scheduled.calls, isEmpty);
      expect(chat(tester).sendController.text, isNotEmpty);
      await leaveTheApp(tester);
    });

    testWidgets('it is hidden while editing a message', (tester) async {
      await openChat(tester);
      chat(tester).editEventNotifier.value = room.messages.first;
      await type(tester, 'hello');

      expect(chat(tester).sendMenuActions(), isEmpty);
      await leaveTheApp(tester);
    });

    testWidgets('a failed support check leaves the other actions in the menu', (
      tester,
    ) async {
      scheduled.supportError = const ScheduledMessageRequestFailed();
      await openChat(tester);
      await type(tester, 'hello');

      await longPressSend(tester);

      expect(find.text(_label), findsOneWidget);
      expect(find.text(_scheduleLabel), findsNothing);
      await leaveTheApp(tester);
    });

    testWidgets('a refusal that arrives after leaving the chat shows nothing', (
      tester,
    ) async {
      scheduled
        ..scheduleGate = Completer<void>()
        ..scheduleError = const ScheduledMessageLimitReached();
      await openChat(tester);
      await type(tester, 'hello');
      await longPressSend(tester);
      await startScheduling(tester);

      await tester.pumpWidget(const SizedBox());
      scheduled.scheduleGate!.complete();
      await tester.pump(const Duration(seconds: 31));

      expect(scheduled.calls, ['schedule hello null']);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a refusal that arrives after leaving the chat is said once '
        'the chat is open again, and the text is kept', (tester) async {
      scheduled
        ..scheduleGate = Completer<void>()
        ..scheduleError = const ScheduledMessageLimitReached();
      await openChat(tester);
      await type(tester, 'hello');
      await tester.pump(const Duration(seconds: 1));
      await longPressSend(tester);
      await startScheduling(tester);
      chatShown.value = false;
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      scheduled.scheduleGate!.complete();
      await tester.pump(const Duration(seconds: 1));

      chatShown.value = true;
      await tester.pumpAndSettle();

      expect(
        find.text(
          'You have too many scheduled messages. Cancel one and try again.',
        ),
        findsOneWidget,
      );
      expect(chat(tester).sendController.text, 'hello');
      expect(chat(tester).schedulingNotifier.value, isFalse);
      await leaveTheApp(tester);
    });

    testWidgets('a room encrypted while the pickers are open is refused and '
        'keeps the text', (tester) async {
      scheduled.scheduleError = const ScheduledMessageRoomEncrypted();
      await openChat(tester);
      await type(tester, 'hello');

      await longPressSend(tester);
      await pickScheduleTime(tester);

      expect(
        find.text('Messages cannot be scheduled in an encrypted room.'),
        findsOneWidget,
      );
      expect(chat(tester).sendController.text, 'hello');
      await leaveTheApp(tester);
    });

    testWidgets('a server that dropped delayed events after the menu opened '
        'is reported and keeps the text', (tester) async {
      scheduled.scheduleError = const ScheduledMessagesUnsupported();
      await openChat(tester);
      await type(tester, 'hello');

      await longPressSend(tester);
      await pickScheduleTime(tester);

      expect(
        find.text('Your server does not support scheduled messages.'),
        findsOneWidget,
      );
      expect(chat(tester).sendController.text, 'hello');
      final checksBefore = scheduled.supportChecks;
      chat(tester).sendMenuActions();
      expect(scheduled.supportChecks, checksBefore + 1);
      await leaveTheApp(tester);
    });

    testWidgets('it is hidden for a command', (tester) async {
      await openChat(tester);
      await type(tester, '/me waves');

      await longPressSend(tester);

      expect(find.text(_scheduleLabel), findsNothing);
      await leaveTheApp(tester);
    });

    testWidgets('text typed while it is scheduling stays in the composer', (
      tester,
    ) async {
      scheduled.scheduleGate = Completer<void>();
      await openChat(tester);
      chat(tester).replyEventNotifier.value = room.messages.first;
      await type(tester, 'hello');
      await longPressSend(tester);
      await startScheduling(tester);

      await type(tester, 'next one');
      await tester.pump(const Duration(seconds: 1));
      scheduled.scheduleGate!.complete();
      await settleSend(tester);

      expect(chat(tester).sendController.text, 'next one');
      expect(await const RoomDraftStorage().read(_roomId), 'next one');
      expect(chat(tester).replyEventNotifier.value, isNull);
      expect(find.text('Message scheduled'), findsOneWidget);
      await leaveTheApp(tester);
    });

    testWidgets('Send stays blocked until the scheduled text has left the '
        'composer', (tester) async {
      scheduled.scheduleGate = Completer<void>();
      await openChat(tester);
      await type(tester, 'hello');
      await longPressSend(tester);
      await startScheduling(tester);
      final controller = chat(tester);
      final blockedWhenCleared = <bool>[];
      void recordBlocked() {
        if (controller.sendController.text.isEmpty) {
          blockedWhenCleared.add(controller.schedulingNotifier.value);
        }
      }

      controller.sendController.addListener(recordBlocked);
      scheduled.scheduleGate!.complete();
      await settleSend(tester);
      controller.sendController.removeListener(recordBlocked);

      expect(blockedWhenCleared, isNotEmpty);
      expect(blockedWhenCleared, everyElement(isTrue));
      expect(controller.schedulingNotifier.value, isFalse);
      await leaveTheApp(tester);
    });

    testWidgets('a reply picked while it is scheduling stays in the composer', (
      tester,
    ) async {
      scheduled.scheduleGate = Completer<void>();
      await openChat(tester);
      chat(tester).replyEventNotifier.value = room.messages.first;
      await type(tester, 'hello');
      await longPressSend(tester);
      await startScheduling(tester);

      final next = _message(room, r'$next', 'Next');
      chat(tester).replyEventNotifier.value = next;
      scheduled.scheduleGate!.complete();
      await settleSend(tester);

      expect(scheduled.calls, [r'schedule hello $first', 'list $_roomId']);
      expect(chat(tester).replyEventNotifier.value, next);
      expect(chat(tester).sendController.text, isEmpty);
      await leaveTheApp(tester);
    });

    testWidgets('an edit started while it is scheduling is kept, and '
        'cancelling it does not bring the scheduled text back', (tester) async {
      scheduled.scheduleGate = Completer<void>();
      await openChat(tester);
      await type(tester, 'see you');
      await longPressSend(tester);
      await startScheduling(tester);

      chat(tester).editAction(editEvent: room.messages.first);
      await tester.pump();
      scheduled.scheduleGate!.complete();
      await settleSend(tester);

      expect(scheduled.calls, ['schedule see you null', 'list $_roomId']);
      expect(chat(tester).editEventNotifier.value, room.messages.first);
      expect(chat(tester).sendController.text, 'Hello');

      chat(tester).cancelEditEventAction();
      await tester.pump();

      expect(chat(tester).sendController.text, isEmpty);
      await leaveTheApp(tester);
    });

    testWidgets('leaving the chat while it is scheduling still drops the '
        'draft', (tester) async {
      scheduled.scheduleGate = Completer<void>();
      await openChat(tester);
      await type(tester, 'hello');
      await tester.pump(const Duration(seconds: 1));
      await longPressSend(tester);
      await startScheduling(tester);
      expect(await const RoomDraftStorage().read(_roomId), 'hello');

      await tester.pumpWidget(const SizedBox());
      scheduled.scheduleGate!.complete();
      await tester.pump(const Duration(seconds: 31));

      expect(await const RoomDraftStorage().read(_roomId), isNull);
    });

    testWidgets('text typed just before leaving is not saved back as a draft '
        'once the server accepts the scheduled text', (tester) async {
      scheduled.scheduleGate = Completer<void>();
      await openChat(tester);
      await type(tester, 'hello');
      await tester.pump(const Duration(seconds: 1));
      await longPressSend(tester);
      await startScheduling(tester);

      await type(tester, 'hello ');
      await tester.pumpWidget(const SizedBox());
      scheduled.scheduleGate!.complete();
      await tester.pump(const Duration(seconds: 31));

      expect(await const RoomDraftStorage().read(_roomId), isNull);
    });

    testWidgets('text typed just before an edit starts is not saved back as a '
        'draft once the server accepts the scheduled text', (tester) async {
      scheduled.scheduleGate = Completer<void>();
      await openChat(tester);
      await type(tester, 'hello');
      await tester.pump(const Duration(seconds: 1));
      await longPressSend(tester);
      await startScheduling(tester);

      await type(tester, 'hello ');
      chat(tester).editAction(editEvent: room.messages.first);
      scheduled.scheduleGate!.complete();
      await tester.pump(const Duration(seconds: 31));

      expect(await const RoomDraftStorage().read(_roomId), isNull);
      await leaveTheApp(tester);
    });

    testWidgets('the server is not asked outside Android and iOS', (
      tester,
    ) async {
      PlatformInfos.isTestingForIOS = false;
      await openChat(tester);

      expect(chat(tester).sendMenuActions(), isEmpty);
      expect(scheduled.supportChecks, 0);
      await leaveTheApp(tester);
    });

    testWidgets('the server is asked about scheduling as the chat opens', (
      tester,
    ) async {
      await openChat(tester);

      expect(scheduled.supportChecks, 2);
      await leaveTheApp(tester);
    });

    testWidgets('the menu opens at once with Send without sound while the '
        'server has not answered, and offers scheduling once it has', (
      tester,
    ) async {
      scheduled.supportGate = Completer<void>();
      await openChat(tester);
      await type(tester, 'hello');

      await longPressSend(tester);

      expect(find.text(_label), findsOneWidget);
      expect(find.text(_scheduleLabel), findsNothing);

      await tester.tapAt(const Offset(5, 5));
      await tester.pumpAndSettle();
      scheduled.supportGate!.complete();
      await tester.pumpAndSettle();
      await longPressSend(tester);

      expect(find.text(_scheduleLabel), findsOneWidget);
      await leaveTheApp(tester);
    });

    testWidgets('a late support answer opens no menu after the text was sent', (
      tester,
    ) async {
      scheduled.supportGate = Completer<void>();
      await openChat(tester);
      await type(tester, 'hello');
      await longPressSend(tester);
      await tester.tapAt(const Offset(5, 5));
      await tester.pumpAndSettle();

      await tester.tap(sendButton);
      await settleSend(tester);
      scheduled.supportGate!.complete();
      await tester.pumpAndSettle();

      expect(client.sentContents, hasLength(1));
      expect(find.byType(TwakeContextMenu), findsNothing);
      await leaveTheApp(tester);
    });

    testWidgets('a support check that failed as the chat opened is asked '
        'again on the next long press', (tester) async {
      scheduled.supportError = const ScheduledMessageRequestFailed();
      await openChat(tester);
      await type(tester, 'hello');
      scheduled.supportError = null;

      await longPressSend(tester);
      await tester.tapAt(const Offset(5, 5));
      await tester.pumpAndSettle();
      await longPressSend(tester);

      expect(find.text(_scheduleLabel), findsOneWidget);
      await leaveTheApp(tester);
    });

    testWidgets('it is hidden while the composer sends from an account that '
        'is not the active one', (tester) async {
      await openChat(tester);
      chat(tester).setSendingClient(_Client());
      await tester.pump();
      await type(tester, 'hello');

      expect(chat(tester).sendMenuActions(), [SendMenuAction.sendWithoutSound]);
      await leaveTheApp(tester);
    });

    testWidgets('an account switch while the pickers are open schedules '
        'nothing and keeps the text', (tester) async {
      await openChat(tester);
      await type(tester, 'hello');
      await longPressSend(tester);
      await tester.tap(find.text(_scheduleLabel));
      await tester.pumpAndSettle();

      activeClient = _Client();
      ProviderScope.containerOf(
        tester.element(find.byType(Chat)),
      ).invalidate(activeMatrixClientProvider);
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();

      expect(scheduled.calls, isEmpty);
      expect(chat(tester).sendController.text, 'hello');
      await leaveTheApp(tester);
    });

    testWidgets('a draft that cannot be removed once the server accepted the '
        'message still clears the composer and says it is scheduled', (
      tester,
    ) async {
      final store = _PrefsStoreFailingFirstRemove(
        PlatformException(code: 'storage-unavailable'),
      );
      SharedPreferencesStorePlatform.instance = store;
      await openChat(tester);
      await type(tester, 'hello');
      await tester.pump(const Duration(seconds: 1));
      await longPressSend(tester);

      await pickScheduleTime(tester);

      expect(store.removalFailed, isTrue);
      expect(scheduled.calls, ['schedule hello null', 'list $_roomId']);
      expect(chat(tester).sendController.text, isEmpty);
      expect(find.text('Message scheduled'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await leaveTheApp(tester);
    });

    testWidgets('a long press on Send while an ordinary send is still removing '
        'the draft schedules nothing', (tester) async {
      final store = _PrefsStoreGatedRemove();
      SharedPreferencesStorePlatform.instance = store;
      await openChat(tester);
      await type(tester, 'hello');
      await tester.pump(const Duration(seconds: 1));

      final sending = chat(tester).send();
      await tester.pump();
      chat(tester).onSendMenuAction(SendMenuAction.scheduleMessage);
      await tester.pumpAndSettle();

      expect(find.text('OK'), findsNothing);
      expect(scheduled.calls, isEmpty);

      store.gate.complete();
      await sending;
      await settleSend(tester);

      expect(scheduled.calls, isNot(contains('schedule hello null')));
      expect(client.sentContents, hasLength(1));
      await leaveTheApp(tester);
    });

    testWidgets('an error from removing the scheduled draft is not swallowed', (
      tester,
    ) async {
      await openChat(tester);
      await type(tester, 'hello');
      await tester.pump(const Duration(seconds: 1));
      SharedPreferencesStorePlatform.instance = _PrefsStoreFailingFirstRemove(
        StateError('storage broken'),
      );
      final escaped = <Object>[];

      runZonedGuarded(
        () => chat(tester).onSendMenuAction(SendMenuAction.scheduleMessage),
        (error, _) => escaped.add(error),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();

      expect(scheduled.calls, ['schedule hello null', 'list $_roomId']);
      expect(escaped, [isStateError]);
      await leaveTheApp(tester);
    });

    testWidgets('a second Schedule while the pickers are open opens no second '
        'picker and schedules once', (tester) async {
      await openChat(tester);
      await type(tester, 'hello');
      await longPressSend(tester);
      await tester.tap(find.text(_scheduleLabel));
      await tester.pumpAndSettle();

      chat(tester).onSendMenuAction(SendMenuAction.scheduleMessage);
      await tester.pumpAndSettle();

      expect(find.text('OK'), findsOneWidget);
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      expect(find.text('OK'), findsNothing);
      expect(scheduled.calls, ['schedule hello null', 'list $_roomId']);
      await leaveTheApp(tester);
    });

    Future<void> openTimePicker(WidgetTester tester, String text) async {
      await openChat(tester);
      await type(tester, text);
      await longPressSend(tester);
      await tester.tap(find.text(_scheduleLabel));
      await tester.pumpAndSettle();
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
    }

    Future<void> confirmTime(WidgetTester tester) async {
      await tester.tap(find.text('OK'));
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
    }

    testWidgets('a text sent while the pickers are open is not scheduled too', (
      tester,
    ) async {
      await openTimePicker(tester, 'hello');

      chat(tester).onInputBarSubmitted();
      await tester.pump(const Duration(seconds: 1));
      await confirmTime(tester);

      expect(client.sentContents.single['body'], 'hello');
      expect(scheduled.calls, isEmpty);
      await leaveTheApp(tester);
    });

    testWidgets('a reply changed while the pickers are open schedules '
        'nothing', (tester) async {
      await openTimePicker(tester, 'hello');

      chat(tester).replyEventNotifier.value = room.messages.first;
      await tester.pump();
      await confirmTime(tester);

      expect(scheduled.calls, isEmpty);
      expect(chat(tester).sendController.text, 'hello');
      await leaveTheApp(tester);
    });

    testWidgets('an edit of a message with the same text started while the '
        'pickers are open schedules nothing', (tester) async {
      await openTimePicker(tester, 'Hello');

      chat(tester).editAction(editEvent: room.messages.first);
      await tester.pump();
      await confirmTime(tester);

      expect(scheduled.calls, isEmpty);
      expect(chat(tester).editEventNotifier.value, room.messages.first);
      await leaveTheApp(tester);
    });

    testWidgets('a time picked after the chat closed schedules nothing', (
      tester,
    ) async {
      await openChat(tester);
      await type(tester, 'hello');
      await longPressSend(tester);
      await tester.tap(find.text(_scheduleLabel));
      await tester.pumpAndSettle();
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();

      chatShown.value = false;
      await tester.pump();
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();

      expect(find.byType(Chat), findsNothing);
      expect(scheduled.calls, isEmpty);
      expect(tester.takeException(), isNull);
      await leaveTheApp(tester);
    });

    testWidgets('text typed just before the server accepts is not saved back '
        'as a draft', (tester) async {
      scheduled.scheduleGate = Completer<void>();
      await openChat(tester);
      await type(tester, 'hello');
      await longPressSend(tester);
      await startScheduling(tester);

      await type(tester, 'hello ');
      scheduled.scheduleGate!.complete();
      await settleSend(tester);

      expect(chat(tester).sendController.text, isEmpty);
      expect(await const RoomDraftStorage().read(_roomId), isNull);
      await leaveTheApp(tester);
    });

    Future<void> reopenWhileScheduling(WidgetTester tester) async {
      scheduled.scheduleGate = Completer<void>();
      await openChat(tester);
      await type(tester, 'hello');
      await tester.pump(const Duration(seconds: 1));
      await longPressSend(tester);
      await startScheduling(tester);
      chatShown.value = false;
      await tester.pumpAndSettle();
      chatShown.value = true;
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      ScaffoldMessenger.of(tester.element(find.byType(Chat))).clearSnackBars();
      await tester.pump(const Duration(seconds: 1));
    }

    testWidgets('a chat reopened while it is scheduling clears the scheduled '
        'text once the server accepts it', (tester) async {
      await reopenWhileScheduling(tester);
      expect(chat(tester).sendController.text, 'hello');

      scheduled.scheduleGate!.complete();
      await settleSend(tester);

      expect(scheduled.calls, [
        'schedule hello null',
        'list $_roomId',
        'list $_roomId',
      ]);
      expect(await const RoomDraftStorage().read(_roomId), isNull);
      expect(chat(tester).sendController.text, isEmpty);
      await leaveTheApp(tester);
    });

    testWidgets('a chat reopened while it is scheduling holds Send', (
      tester,
    ) async {
      await reopenWhileScheduling(tester);

      expect(sendSpinner, findsOneWidget);
      expect(sendButton, findsNothing);
      chat(tester).onInputBarSubmitted();
      await tester.pump(const Duration(seconds: 1));
      scheduled.scheduleGate!.complete();
      await settleSend(tester);

      expect(scheduled.calls, [
        'schedule hello null',
        'list $_roomId',
        'list $_roomId',
      ]);
      expect(client.sentContents, isEmpty);
      expect(sendSpinner, findsNothing);
      await leaveTheApp(tester);
    });

    testWidgets('a pasted image while it is scheduling is held, so the text '
        'is not taken as its caption', (tester) async {
      scheduled.scheduleGate = Completer<void>();
      await openChat(tester);
      await type(tester, 'hello');
      await longPressSend(tester);
      await startScheduling(tester);
      final paths = _CountingTmpPaths();
      final originalPaths = PathProviderPlatform.instance;
      PathProviderPlatform.instance = paths;
      addTearDown(() => PathProviderPlatform.instance = originalPaths);
      final pasted = [
        MatrixImageFile(bytes: Uint8List.fromList([1]), name: 'a.png'),
      ];

      chat(tester).onPasteImages(pasted);
      await tester.pump();

      expect(paths.asked, 0);
      scheduled.scheduleGate!.complete();
      await settleSend(tester);
      chat(tester).onPasteImages(pasted);
      await tester.pump();
      expect(paths.asked, 1);
      await leaveTheApp(tester);
    });

    testWidgets('the image button while it is scheduling opens no picker', (
      tester,
    ) async {
      final picker = _CountingImagePicker();
      final originalPicker = ImagePickerPlatform.instance;
      ImagePickerPlatform.instance = picker;
      addTearDown(() => ImagePickerPlatform.instance = originalPicker);
      scheduled.scheduleGate = Completer<void>();
      await openChat(tester);
      await type(tester, 'hello');
      await longPressSend(tester);
      await startScheduling(tester);

      chat(tester).onPickImageClick();
      await tester.pump();

      expect(picker.opened, 0);
      scheduled.scheduleGate!.complete();
      await settleSend(tester);
      chat(tester).onPickImageClick();
      await tester.pump();
      expect(picker.opened, 1);
      await leaveTheApp(tester);
    });

    List<String> recordPermissionRequests(WidgetTester tester) {
      const permissions = MethodChannel(
        'flutter.baseflow.com/permissions/methods',
      );
      final asked = <String>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        permissions,
        (call) {
          asked.add(call.method);
          return Completer<Object?>().future;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          permissions,
          null,
        ),
      );
      return asked;
    }

    testWidgets('the media picker while it is scheduling asks for no '
        'permission', (tester) async {
      final asked = recordPermissionRequests(tester);
      scheduled.scheduleGate = Completer<void>();
      await openChat(tester);
      chat(tester).permissionHandlerService = PermissionHandlerService.on(
        'ios',
      );
      await type(tester, 'hello');
      await longPressSend(tester);
      await startScheduling(tester);
      final context = tester.element(find.byType(Chat));

      chat(tester).onSendFileClick(context);
      await tester.pump();

      expect(asked, isEmpty);
      scheduled.scheduleGate!.complete();
      await settleSend(tester);
      chat(tester).onSendFileClick(context);
      await tester.pump();
      expect(asked, isNotEmpty);
      await leaveTheApp(tester);
    });

    testWidgets('the camera while it is scheduling asks for no permission', (
      tester,
    ) async {
      final asked = recordPermissionRequests(tester);
      scheduled.scheduleGate = Completer<void>();
      await openChat(tester);
      await type(tester, 'hello');
      await longPressSend(tester);
      await startScheduling(tester);
      final context = tester.element(find.byType(Chat));

      chat(
        tester,
      ).onAttachmentMenuSelected(context, AttachmentMenuAction.camera);
      await tester.pump();

      expect(asked, isEmpty);
      scheduled.scheduleGate!.complete();
      await settleSend(tester);
      chat(
        tester,
      ).onAttachmentMenuSelected(context, AttachmentMenuAction.camera);
      await tester.pump();
      expect(asked, isNotEmpty);
      await leaveTheApp(tester);
    });

    testWidgets('an unknown command asks before scheduling, and cancelling '
        'schedules nothing', (tester) async {
      await openChat(tester);
      await type(tester, '/nope now');
      await longPressSend(tester);

      await tester.tap(find.text(_scheduleLabel));
      await tester.pumpAndSettle();
      expect(find.text('Command invalid'), findsOneWidget);
      await tester.tap(find.text('CANCEL'));
      await tester.pumpAndSettle();

      expect(find.text('OK'), findsNothing);
      expect(scheduled.calls, isEmpty);
      expect(chat(tester).sendController.text, '/nope now');
      await leaveTheApp(tester);
    });

    testWidgets('an unknown command confirmed as text is scheduled as text', (
      tester,
    ) async {
      await openChat(tester);
      await type(tester, '/nope now');
      await longPressSend(tester);

      await tester.tap(find.text(_scheduleLabel));
      await tester.pumpAndSettle();
      await tester.tap(find.text('SEND AS TEXT'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();

      expect(scheduled.calls, ['schedule /nope now null', 'list $_roomId']);
      expect(chat(tester).sendController.text, isEmpty);
      await leaveTheApp(tester);
    });

    testWidgets('a text that starts with a path is scheduled without asking '
        'about a command', (tester) async {
      await openChat(tester);
      await type(tester, '/home/alice is broken');
      await longPressSend(tester);

      await tester.tap(find.text(_scheduleLabel));
      await tester.pumpAndSettle();
      expect(find.text('Command invalid'), findsNothing);
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();

      expect(scheduled.calls, [
        'schedule /home/alice is broken null',
        'list $_roomId',
      ]);
      await leaveTheApp(tester);
    });

    testWidgets('an edit started after the text changed brings that text back '
        'when it is cancelled', (tester) async {
      scheduled.scheduleGate = Completer<void>();
      await openChat(tester);
      await type(tester, 'see you');
      await longPressSend(tester);
      await startScheduling(tester);

      await type(tester, 'other');
      chat(tester).editAction(editEvent: room.messages.first);
      await tester.pump();
      scheduled.scheduleGate!.complete();
      await settleSend(tester);
      chat(tester).cancelEditEventAction();
      await tester.pump();

      expect(chat(tester).sendController.text, 'other');
      await leaveTheApp(tester);
    });
  });

  testWidgets('an action picked after the Send button is gone does nothing', (
    tester,
  ) async {
    final inputText = ValueNotifier('hello');
    final picked = <SendMenuAction>[];
    await tester.pumpWidget(
      Builder(
        builder: (context) => MaterialApp(
          locale: const Locale('en'),
          theme: TwakeThemes.buildTheme(context, Brightness.light),
          localizationsDelegates: L10n.localizationsDelegates,
          supportedLocales: L10n.supportedLocales,
          home: Scaffold(
            body: Center(
              child: ChatInputRowSendBtn(
                inputText: inputText,
                onTap: () {},
                menuActions: () => SendMenuAction.values,
                onMenuAction: picked.add,
                audioRecordStateNotifier: ValueNotifier(
                  AudioRecordState.initial,
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await longPressSend(tester);

    inputText.value = '';
    await tester.pump();
    await tester.tap(find.text(_label));
    await tester.pumpAndSettle();

    expect(picked, isEmpty);
  });

  group('a tap-to-record voice message', () {
    const permissions = MethodChannel(
      'flutter.baseflow.com/permissions/methods',
    );
    late Directory temp;
    late FakeRecordPlatform recorder;
    late RecordPlatform originalRecorder;
    late PathProviderPlatform originalPaths;

    setUp(() {
      temp = Directory.systemTemp.createTempSync('chat_voice_test_');
      recorder = FakeRecordPlatform();
      originalRecorder = RecordPlatform.instance;
      originalPaths = PathProviderPlatform.instance;
      RecordPlatform.instance = recorder;
      PathProviderPlatform.instance = FakePathProvider(temp);
    });

    tearDown(() {
      RecordPlatform.instance = originalRecorder;
      PathProviderPlatform.instance = originalPaths;
      temp.deleteSync(recursive: true);
    });

    void connectivity(WidgetTester tester) {
      const status = EventChannel(
        'dev.fluttercommunity.plus/connectivity_status',
      );
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockStreamHandler(
        status,
        MockStreamHandler.inline(onListen: (_, _) {}),
      );
      addTearDown(() => messenger.setMockStreamHandler(status, null));
    }

    void microphone(WidgetTester tester, {required bool granted}) {
      final messenger = tester.binding.defaultBinaryMessenger;
      final status = granted ? 1 : 0;
      messenger.setMockMethodCallHandler(permissions, (call) async {
        if (call.method == 'requestPermissions') {
          return {
            for (final permission in call.arguments as List)
              permission as int: status,
          };
        }
        return status;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(permissions, null));
    }

    Finder iconButton(String imagePath) => find.byWidgetPredicate(
      (widget) => widget is TwakeIconButton && widget.imagePath == imagePath,
    );

    testWidgets('a refused microphone is said in a snackbar', (tester) async {
      microphone(tester, granted: false);
      final handle = tester.ensureSemantics();
      await openChat(tester);

      tester.semantics.tap(find.semantics.byLabel('Record voice message'));
      await tester.pumpAndSettle();
      final overflow = tester.takeException();
      if (overflow != null) expect('$overflow', contains('overflowed'));
      await tester.tap(find.text('Later'));
      await tester.pumpAndSettle();

      expect(recorder.starts, 0);
      expect(
        find.descendant(
          of: find.byType(SnackBar),
          matching: find.textContaining(
            RegExp('microphone', caseSensitive: false),
          ),
        ),
        findsOneWidget,
      );
      handle.dispose();
    });

    testWidgets('under one second is cancelled, not sent', (tester) async {
      microphone(tester, granted: true);
      connectivity(tester);
      final handle = tester.ensureSemantics();
      await openChat(tester);
      tester.semantics.tap(find.semantics.byLabel('Record voice message'));
      await tester.pumpAndSettle();
      expect(recorder.starts, 1);
      expect(temp.listSync(), hasLength(1));

      await tester.tap(iconButton(Assets.images.icSend.path));
      for (var i = 0; i < 20; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 5)),
        );
        await tester.pump();
      }

      expect(room.sendingFilePlaceholders, isEmpty, reason: 'nothing is sent');
      expect(client.sentContents, isEmpty, reason: 'nothing is sent');
      expect(temp.listSync(), isEmpty, reason: 'the file is dropped');
      expect(recorder.recording, isFalse);
      expect(find.byType(SnackBar), findsNothing, reason: 'not a failure');
      expect(find.bySemanticsLabel('Record voice message'), findsOneWidget);
      await settleSend(tester);
      handle.dispose();
    });
  });
}
