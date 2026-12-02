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
import 'package:twake_chat/data/connection/datasources_impl/connection_datasource_impl.provider.dart';
import 'package:twake_chat/config/themes.dart';
import 'package:twake_chat/di/global/get_it_initializer.dart';
import 'package:twake_chat/domain/usecase/room/chat_get_pinned_events_interactor.dart';
import 'package:twake_chat/domain/usecase/room/delete_event_interactor.dart';
import 'package:twake_chat/domain/usecase/room/report_content_interactor.dart';
import 'package:twake_chat/domain/usecase/room/unblock_user_interactor.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/chat/chat.dart';
import 'package:twake_chat/pages/chat/chat_pinned_events/pinned_events_controller.dart';
import 'package:twake_chat/pages/chat/chat_report_message_additional_reason_dialog.dart';
import 'package:twake_chat/pages/chat/events/audio_message/audio_player_widget.dart';
import 'package:twake_chat/providers/active_matrix_client_provider.dart';
import 'package:twake_chat/utils/manager/upload_manager/upload_manager.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';
import 'package:twake_chat/utils/search/search_engine.dart';
import 'package:twake_chat/widgets/matrix.dart';
import 'package:twake_chat/widgets/twake_app.dart';
import 'package:visibility_detector/visibility_detector.dart';

import '../../fake_client.dart';

const _roomId = '!room:example.org';
const _me = '@alice:example.org';
const _reported = 'The content has been reported to the server admins';

typedef _EventReport = ({String eventId, String? reason});

class _Client extends Client {
  _Client()
    : super(
        'chat-report-message-test',
        httpClient: FakeMatrixApi(),
        database: MockDatabase(),
      );

  late final _Room room = _Room(this);

  final reports = <_EventReport>[];

  Exception? reportError;

  @override
  String? get userID => _me;

  @override
  Room? getRoomById(String id) => id == _roomId ? room : null;

  @override
  Future<void> reportEvent(
    String roomId,
    String eventId, {
    String? reason,
    int? score,
  }) async {
    reports.add((eventId: eventId, reason: reason));
    final error = reportError;
    if (error != null) throw error;
  }
}

class _Room extends Room {
  _Room(Client client) : super(id: _roomId, client: client);

  late final messages = [
    _message(this, r'$second', 'Bye'),
    _message(this, r'$first', 'Hello'),
  ];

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

Event _message(Room room, String id, String body) => Event(
  content: {'body': body, 'msgtype': MessageTypes.Text},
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
      ..registerFactory(ReportContentInteractor.new)
      ..registerSingleton<UploadManager>(_NoUploads())
      ..registerSingleton(const SearchEngine());
    client = _Client();
  });

  tearDown(() async {
    await getIt.reset();
  });

  Future<void> openChat(WidgetTester tester) async {
    final router = GoRouter(
      navigatorKey: TwakeApp.routerKey = GlobalKey<NavigatorState>(),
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
  }

  Future<void> tapText(WidgetTester tester, String text) async {
    await tester.tap(find.text(text));
    await tester.pumpAndSettle();
  }

  ChatController chat(WidgetTester tester) =>
      tester.state<ChatController>(find.byType(Chat));

  Future<void> reportFromTheMessageMenu(WidgetTester tester) async {
    await tester.longPress(find.text('Hello'));
    await tester.pumpAndSettle();
    await tapText(tester, 'More');
    await tapText(tester, 'Report');
  }

  Future<void> openReportFromTheMessageMenu(WidgetTester tester) async {
    await openChat(tester);
    await reportFromTheMessageMenu(tester);
  }

  Future<void> openReportWithAMessageSelected(WidgetTester tester) async {
    await openChat(tester);
    chat(tester).onSelectMessage(client.room.messages.first);
    await tester.pumpAndSettle();
    expect(chat(tester).selectedEvents, isNotEmpty);
    await reportFromTheMessageMenu(tester);
  }

  testWidgets('report_fromTheMessageMenu_sendsThePickedReasonWithoutConfirm', (
    tester,
  ) async {
    await openReportWithAMessageSelected(tester);

    await tapText(tester, 'Spam');

    expect(client.reports, [(eventId: r'$first', reason: 'Spam')]);
    expect(find.text('Send this report?'), findsNothing);
    expect(find.text(_reported), findsOneWidget);
    expect(chat(tester).selectedEvents, isEmpty);
  });

  testWidgets('report_fromTheMessageMenu_withOther_sendsTheComment', (
    tester,
  ) async {
    await openReportFromTheMessageMenu(tester);
    await tapText(tester, 'Other');
    await tester.enterText(
      find.descendant(
        of: find.byType(ChatReportMessageAdditionalReasonDialog),
        matching: find.byType(TextField),
      ),
      'rude',
    );

    await tapText(tester, 'Send Report');

    expect(client.reports, [(eventId: r'$first', reason: 'Other: rude')]);
    expect(find.text('Send this report?'), findsNothing);
  });

  testWidgets(
    'report_fromTheMessageMenu_whenThePickerIsDismissed_sendsNothing',
    (tester) async {
      await openReportFromTheMessageMenu(tester);

      await tester.tapAt(const Offset(5, 5));
      await tester.pumpAndSettle();

      expect(client.reports, isEmpty);
    },
  );

  testWidgets(
    'report_fromTheMessageMenu_whenTheServerFails_showsTheErrorOnce',
    (tester) async {
      client.reportError = Exception('server error');
      await openReportWithAMessageSelected(tester);

      await tapText(tester, 'Spam');

      expect(client.reports, [(eventId: r'$first', reason: 'Spam')]);
      expect(find.text('Oops, something went wrong…'), findsOneWidget);
      expect(find.text('Send this report?'), findsNothing);
      expect(find.text(_reported), findsNothing);
      expect(chat(tester).selectedEvents, isEmpty);
    },
  );

  testWidgets('report_ofAnAlbum_sendsOneReportPerMessage', (tester) async {
    await openChat(tester);
    final album = client.room.messages.reversed.toList();
    chat(tester).reportEventAction(album.first, albumEvents: album);
    await tester.pumpAndSettle();

    await tapText(tester, 'Spam');

    expect(client.reports, [
      (eventId: r'$first', reason: 'Spam'),
      (eventId: r'$second', reason: 'Spam'),
    ]);
  });
}
