// Each way a jump to a message reaches its row (#3243).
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
import 'package:shared_preferences/shared_preferences.dart';
import 'package:twake_chat/data/connection/datasources_impl/connection_datasource_impl.provider.dart';
import 'package:twake_chat/config/themes.dart';
import 'package:twake_chat/di/global/get_it_initializer.dart';
import 'package:twake_chat/domain/usecase/room/chat_get_pinned_events_interactor.dart';
import 'package:twake_chat/domain/usecase/room/delete_event_interactor.dart';
import 'package:twake_chat/domain/usecase/room/unblock_user_interactor.dart';
import 'package:twake_chat/pages/chat/chat_pinned_events/pinned_events_controller.dart';
import 'package:twake_chat/utils/manager/upload_manager/upload_manager.dart';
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
const _messageCount = 150;
const _window = 40;

class _Client extends Client {
  _Client()
    : super(
        'chat-scroll-to-event-test',
        httpClient: FakeMatrixApi(),
        database: MockDatabase(),
      );

  late final _Room room = _Room(this);

  @override
  String? get userID => _me;

  @override
  Room? getRoomById(String id) => id == _roomId ? room : null;
}

/// A room of [_messageCount] messages; a timeline opened on an event holds
/// the [window] messages around it, like `/context`.
class _Room extends Room {
  _Room(Client client) : super(id: _roomId, client: client);

  /// Oldest first.
  late final List<Event> all = [
    for (var i = 0; i < _messageCount; i++) _message(this, i),
  ];

  /// The events a timeline was opened on.
  final contextIds = <String>[];

  int window = _window;

  @override
  Future<void> setTyping(bool isTyping, {int? timeout}) async {}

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
  }) async {
    if (eventContextId != null) contextIds.add(eventContextId);
    final at = eventContextId == null
        ? all.length - 1
        : all.indexWhere((event) => event.eventId == eventContextId);
    final from = (at - window).clamp(0, all.length);
    final to = eventContextId == null
        ? all.length
        : (at + window + 1).clamp(0, all.length);
    return Timeline(
      room: this,
      chunk: TimelineChunk(events: all.sublist(from, to).reversed.toList()),
      onChange: onChange,
      onRemove: onRemove,
      onInsert: onInsert,
      onNewEvent: onNewEvent,
      onUpdate: onUpdate,
    )..allowNewEvent = eventContextId == null;
  }
}

String _id(int i) => '\$m$i';

Event _message(Room room, int i) => Event(
  content: {'body': 'Message $i', 'msgtype': MessageTypes.Text},
  type: EventTypes.Message,
  eventId: _id(i),
  senderId: '@bob:example.org',
  originServerTs: DateTime(2026, 11, 23).add(Duration(minutes: i)),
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

  Future<ChatController> openChat(WidgetTester tester) async {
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
    await tester.pumpAndSettle();
    client.room.contextIds.clear();
    return tester.state<ChatController>(find.byType(Chat));
  }

  Future<bool> jump(WidgetTester tester, Future<bool> Function() run) async {
    final result = run();
    await tester.pumpAndSettle();
    // Past the debounced mark-as-read the jump's last scroll triggers.
    await tester.pump(const Duration(seconds: 3));
    return result;
  }

  // Rows are keyed by the timeline's own id string (`GlobalObjectKey`).
  Finder row(int i) => find.byKey(
    GlobalObjectKey(client.room.all[i].eventId),
    skipOffstage: false,
  );

  void expectTinted(
    WidgetTester tester,
    ChatController controller,
    int i, {
    bool centered = true,
  }) {
    expect(controller.highlightedEventIdNotifier.value, _id(i));
    final viewport = tester.getRect(find.byType(CustomScrollView));
    final dy = tester.getCenter(row(i)).dy;
    expect(dy, inInclusiveRange(viewport.top, viewport.bottom));
    if (centered) {
      expect(dy, moreOrLessEquals(viewport.center.dy, epsilon: 1));
    }
  }

  testWidgets('a message on screen is tinted in place', (tester) async {
    final controller = await openChat(tester);
    const last = _messageCount - 2;

    final landed = await jump(
      tester,
      () => controller.landOnEventId(_id(last), allowContextualReload: false),
    );

    expect(landed, isTrue);
    // The list cannot scroll past its newest message to center it.
    expectTinted(tester, controller, last, centered: false);
    expect(client.room.contextIds, isEmpty);
  });

  testWidgets('a loaded message off screen is scrolled to without a reload', (
    tester,
  ) async {
    final controller = await openChat(tester);
    const target = _messageCount - 30;
    expect(find.text('Message $target').hitTestable(), findsNothing);

    final landed = await jump(
      tester,
      () => controller.landOnEventId(_id(target), allowContextualReload: false),
    );

    expect(landed, isTrue);
    expectTinted(tester, controller, target);
    expect(client.room.contextIds, isEmpty);
  });

  testWidgets('a message out of the loaded window reloads the timeline around '
      'it, then is centered and tinted', (tester) async {
    final controller = await openChat(tester);
    const target = 40;

    final landed = await jump(
      tester,
      () => controller.scrollToEventId(_id(target)),
    );

    expect(landed, isTrue);
    expect(client.room.contextIds, [_id(target)]);
    expectTinted(tester, controller, target);
  });

  testWidgets('a second jump supersedes the first: only the second lands and '
      'is tinted', (tester) async {
    final controller = await openChat(tester);
    const first = 40;
    const second = 100;

    final firstJump = controller.scrollToEventId(_id(first));
    final secondJump = controller.scrollToEventId(_id(second));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 3));

    expect(await firstJump, isFalse);
    expect(await secondJump, isTrue);
    expectTinted(tester, controller, second);
  });

  group('a live timeline of more than 60 events', () {
    setUp(() => client.room.window = 70);

    testWidgets('a message on screen is tinted without a reload', (
      tester,
    ) async {
      final controller = await openChat(tester);
      const last = _messageCount - 2;

      final landed = await jump(
        tester,
        () => controller.scrollToEventId(_id(last)),
      );

      expect(landed, isTrue);
      expect(client.room.contextIds, isEmpty);
      expectTinted(tester, controller, last, centered: false);
    });

    testWidgets('a loaded message off screen reloads the timeline around it', (
      tester,
    ) async {
      final controller = await openChat(tester);
      const target = _messageCount - 30;

      final landed = await jump(
        tester,
        () => controller.scrollToEventId(_id(target)),
      );

      expect(landed, isTrue);
      expect(client.room.contextIds, [_id(target)]);
      expectTinted(tester, controller, target);
    });
  });

  testWidgets('an unknown message neither scrolls nor tints', (tester) async {
    final controller = await openChat(tester);
    final offset = controller.scrollController.offset;

    final landed = await jump(
      tester,
      () => controller.landOnEventId(r'$unknown', allowContextualReload: false),
    );

    expect(landed, isFalse);
    expect(controller.highlightedEventIdNotifier.value, isNull);
    expect(controller.scrollController.offset, offset);
  });

  testWidgets('opening on an unread message puts it at the top without a '
      'tint', (tester) async {
    final controller = await openChat(tester);
    const target = _messageCount - 15;

    await jump(
      tester,
      () => controller.scrollToEventId(
        _id(target),
        highlight: false,
        allowContextualReload: false,
      ),
    );

    expect(controller.highlightedEventIdNotifier.value, isNull);
    final viewport = tester.getRect(find.byType(CustomScrollView));
    expect(
      tester.getTopLeft(row(target)).dy,
      inInclusiveRange(viewport.top, viewport.top + 40),
    );
  });

  group('sending from a scrolled-up position', () {
    setUp(() => SharedPreferences.setMockInitialValues({}));

    Future<({double before, double after, double bottom})> sendFromHistory(
      WidgetTester tester, {
      Event? editing,
    }) async {
      final controller = await openChat(tester);
      final scroll = controller.scrollController;
      scroll.jumpTo(scroll.position.minScrollExtent / 2);
      await tester.pumpAndSettle();
      final before = scroll.offset;
      controller.editEventNotifier.value = editing;
      await tester.enterText(find.byType(TextField), 'Changed');
      await tester.pump();

      final sent = controller.send();
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(seconds: 1));
      }
      await sent;
      final result = (
        before: before,
        after: scroll.offset,
        bottom: scroll.position.maxScrollExtent,
      );
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 31));
      return result;
    }

    testWidgets('an edit keeps the position', (tester) async {
      final scroll = await sendFromHistory(
        tester,
        editing: client.room.all[_messageCount - 20],
      );

      expect(scroll.before, isNot(scroll.bottom));
      expect(scroll.after, scroll.before);
    });

    testWidgets('an edit at the bottom that makes the last message taller '
        'keeps it fully visible', (tester) async {
      final controller = await openChat(tester);
      final scroll = controller.scrollController;
      final sentAfterOpening = Event(
        content: {'body': 'Sent after opening', 'msgtype': MessageTypes.Text},
        type: EventTypes.Message,
        eventId: r'$new',
        senderId: _me,
        originServerTs: DateTime(2026, 11, 24),
        room: client.room,
      );
      controller.timeline!.events.insert(0, sentAfterOpening);
      controller.updateView();
      await tester.pumpAndSettle();
      controller.editEventNotifier.value = sentAfterOpening;
      await tester.enterText(find.byType(TextField), 'Changed');
      await tester.pump();
      final bottomBefore = scroll.position.maxScrollExtent;
      expect(scroll.offset, bottomBefore);

      final sent = controller.send();
      await tester.pump();
      sentAfterOpening.content['body'] = 'Changed\ninto\nfour\nlines';
      controller.updateView();
      for (var i = 0; i < 50; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      await sent;

      expect(scroll.position.maxScrollExtent, greaterThan(bottomBefore));
      expect(scroll.offset, scroll.position.maxScrollExtent);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 31));
    });

    testWidgets('an edit in a timeline opened around a message goes back to '
        'the live timeline, which shows the edit', (tester) async {
      final controller = await openChat(tester);
      const target = _messageCount - 100;
      await jump(tester, () => controller.scrollToEventId(_id(target)));
      expect(controller.timeline!.allowNewEvent, isFalse);
      controller.editEventNotifier.value = client.room.all[target];
      await tester.enterText(find.byType(TextField), 'Changed');
      await tester.pump();

      final sent = controller.send();
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(seconds: 1));
      }
      await sent;

      expect(controller.timeline!.allowNewEvent, isTrue);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 31));
    });

    testWidgets('a new message goes to the bottom', (tester) async {
      final scroll = await sendFromHistory(tester);

      expect(scroll.after, scroll.bottom);
    });
  });
}
