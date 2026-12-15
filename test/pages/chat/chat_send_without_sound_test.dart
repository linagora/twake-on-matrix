import 'dart:async';
import 'dart:io' show File;

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/cupertino.dart' show CupertinoActivityIndicator;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show PlatformException;
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderScope;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:just_audio/just_audio.dart';
import 'package:matrix/matrix.dart';
import 'package:matrix/src/models/timeline_chunk.dart';
import 'package:provider/provider.dart' show Provider;
import 'package:shared_preferences/shared_preferences.dart';
// ignore: depend_on_referenced_packages
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';
import 'package:twake_chat/config/app_config.dart';
import 'package:twake_chat/config/themes.dart';
import 'package:twake_chat/data/scheduled_message/datasources_impl/scheduled_message_source.provider.dart';
import 'package:twake_chat/di/global/get_it_initializer.dart';
import 'package:twake_chat/domain/scheduled_message/exceptions/scheduled_message_exception.dart';
import 'package:twake_chat/domain/usecase/room/chat_get_pinned_events_interactor.dart';
import 'package:twake_chat/domain/usecase/room/delete_event_interactor.dart';
import 'package:twake_chat/domain/usecase/room/report_content_interactor.dart';
import 'package:twake_chat/domain/usecase/room/unblock_user_interactor.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/chat/chat.dart';
import 'package:twake_chat/pages/chat/chat_input_row_send_btn.dart';
import 'package:twake_chat/pages/chat/chat_pinned_events/pinned_events_controller.dart';
import 'package:twake_chat/pages/chat/events/audio_message/audio_player_widget.dart';
import 'package:twake_chat/pages/chat/send_menu_action.dart';
import 'package:twake_chat/utils/room_draft_storage.dart';
import 'package:twake_chat/presentation/mixins/audio_mixin.dart';
import 'package:twake_chat/providers/active_matrix_client_provider.dart';
import 'package:twake_chat/utils/manager/upload_manager/upload_manager.dart';
import 'package:twake_chat/utils/network_connection_service.dart';
import 'package:twake_chat/utils/platform_infos.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';
import 'package:twake_chat/utils/search/search_engine.dart';
import 'package:twake_chat/widgets/context_menu/twake_context_menu.dart';
import 'package:twake_chat/widgets/matrix.dart';
import 'package:twake_chat/widgets/twake_app.dart';
import 'package:visibility_detector/visibility_detector.dart';

import '../../domain/scheduled_message/usecases/fake_scheduled_message_source.dart';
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

  @override
  Future<bool> remove(String key) async {
    if (_failed) return super.remove(key);
    _failed = true;
    throw _error;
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

  group('Schedule message', () {
    testWidgets('a long press on Send offers it, and a picked time schedules '
        'the text instead of sending it', (tester) async {
      await openChat(tester);
      await type(tester, 'hello');

      await longPressSend(tester);
      await pickScheduleTime(tester);

      expect(scheduled.calls, ['schedule hello null']);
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

      expect(scheduled.calls, [r'schedule hello $first']);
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
        await chat(tester).sendMenuActions(),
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

      expect(await chat(tester).sendMenuActions(), [
        SendMenuAction.sendWithoutSound,
      ]);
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
      expect(scheduled.calls, ['schedule hello null']);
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

      expect(await chat(tester).sendMenuActions(), isEmpty);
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

      expect(scheduled.calls, [r'schedule hello $first']);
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

      expect(scheduled.calls, ['schedule see you null']);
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

    testWidgets('the server is not asked outside Android and iOS', (
      tester,
    ) async {
      PlatformInfos.isTestingForIOS = false;
      await openChat(tester);

      expect(await chat(tester).sendMenuActions(), isEmpty);
      expect(scheduled.supportChecks, 0);
      await leaveTheApp(tester);
    });

    testWidgets('the server is asked about scheduling as the chat opens', (
      tester,
    ) async {
      await openChat(tester);

      expect(scheduled.supportChecks, 1);
      await leaveTheApp(tester);
    });

    testWidgets('a second long press while the server is being asked opens no '
        'second menu', (tester) async {
      scheduled.supportGate = Completer<void>();
      await openChat(tester);
      await type(tester, 'hello');

      final first = chat(tester).sendMenuActions();
      expect(await chat(tester).sendMenuActions(), isEmpty);
      scheduled.supportGate!.complete();

      expect(await first, contains(SendMenuAction.scheduleMessage));
      await leaveTheApp(tester);
    });

    testWidgets('it is hidden while the composer sends from an account that '
        'is not the active one', (tester) async {
      await openChat(tester);
      chat(tester).setSendingClient(_Client());
      await tester.pump();
      await type(tester, 'hello');

      expect(await chat(tester).sendMenuActions(), [
        SendMenuAction.sendWithoutSound,
      ]);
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

    testWidgets('an edit started while the server is being asked gets no '
        'menu', (tester) async {
      scheduled.supportGate = Completer<void>();
      await openChat(tester);
      await type(tester, 'hello');

      final actions = chat(tester).sendMenuActions();
      chat(tester).editEventNotifier.value = room.messages.first;
      scheduled.supportGate!.complete();

      expect(await actions, isEmpty);
      await leaveTheApp(tester);
    });

    testWidgets('a draft that cannot be removed once the server accepted the '
        'message still clears the composer and says it is scheduled', (
      tester,
    ) async {
      await openChat(tester);
      await type(tester, 'hello');
      await tester.pump(const Duration(seconds: 1));
      await longPressSend(tester);
      SharedPreferencesStorePlatform.instance = _PrefsStoreFailingFirstRemove(
        PlatformException(code: 'storage-unavailable'),
      );

      await pickScheduleTime(tester);

      expect(scheduled.calls, ['schedule hello null']);
      expect(chat(tester).sendController.text, isEmpty);
      expect(find.text('Message scheduled'), findsOneWidget);
      expect(tester.takeException(), isNull);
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

      expect(scheduled.calls, ['schedule hello null']);
      expect(escaped, [isStateError]);
      await leaveTheApp(tester);
    });

    testWidgets('pickers answered after another scheduling took the composer '
        'schedule nothing', (tester) async {
      await openChat(tester);
      await type(tester, 'hello');
      await longPressSend(tester);
      await tester.tap(find.text(_scheduleLabel));
      await tester.pumpAndSettle();
      chat(tester).onSendMenuAction(SendMenuAction.scheduleMessage);
      await tester.pumpAndSettle();
      scheduled.scheduleGate = Completer<void>();

      final ok = find.text('OK').hitTestable();
      await tester.tap(ok);
      await tester.pumpAndSettle();
      await tester.tap(ok);
      await tester.pump(const Duration(seconds: 1));
      await tester.tap(ok);
      await tester.pump(const Duration(seconds: 1));
      await tester.tap(ok);
      await tester.pump(const Duration(seconds: 1));

      expect(scheduled.calls, ['schedule hello null']);
      scheduled.scheduleGate!.complete();
      await settleSend(tester);
      expect(scheduled.calls, ['schedule hello null']);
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
  });

  testWidgets('a menu answer that arrives after the Send button is gone opens '
      'no menu', (tester) async {
    final answer = Completer<List<SendMenuAction>>();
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
                inputText: ValueNotifier('hello'),
                onTap: () {},
                menuActions: () => answer.future,
                onMenuAction: (_) {},
                audioRecordStateNotifier: ValueNotifier(
                  AudioRecordState.initial,
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.longPress(sendButton);
    await tester.pump();

    await tester.pumpWidget(const SizedBox());
    answer.complete(SendMenuAction.values);
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.byType(TwakeContextMenu), findsNothing);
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
                menuActions: () async => SendMenuAction.values,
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
}
