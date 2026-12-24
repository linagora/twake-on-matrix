// ignore_for_file: implementation_imports

import 'package:twake_chat/config/themes.dart';
import 'package:twake_chat/di/global/get_it_initializer.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/chat/events/message/message_content_with_timestamp_builder.dart';
import 'package:twake_chat/utils/custom_scroll_behaviour.dart';
import 'package:twake_chat/utils/manager/upload_manager/models/retry_upload_result.dart';
import 'package:twake_chat/utils/manager/upload_manager/models/upload_file_info.dart';
import 'package:twake_chat/utils/manager/upload_manager/upload_manager.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';
import 'package:twake_chat/widgets/theme_builder.dart';
import 'package:twake_chat/widgets/twake_components/twake_toast/twake_toast.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/domain/drive/entities/drive_config.dart';
import 'package:twake_chat/providers/drive_config_provider.dart';
import 'package:matrix/matrix.dart';
import 'package:matrix/src/models/timeline_chunk.dart';

import '../../../../fake_client.dart';
import '../../../../providers/fake_active_user_id.dart';

class _FakeUploadManager implements UploadManager {
  final retried = <Event>[];

  @override
  Future<RetryUploadResult> retryUpload(Event event) async {
    retried.add(event);
    return RetryUploadResult.started;
  }

  @override
  Future<UploadFileInfo?> getUploadFileInfo(
    String eventId, {
    required Room room,
  }) async => null;

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

typedef _SentEvent = ({
  Map<String, dynamic> content,
  String type,
  String? txid,
});

class _SendSpyRoom extends Room {
  _SendSpyRoom({required super.id, required super.client});

  final sent = <_SentEvent>[];

  Future<String?> Function(String? txid) answer = _accepted;

  static Future<String?> _accepted(String? txid) async => txid;

  void reset() {
    sent.clear();
    answer = _accepted;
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
    sent.add((content: content, type: type, txid: txid));
    return answer(txid);
  }
}

class _FakeClient extends Client {
  _FakeClient()
    : super(
        'failed-message-context-menu-test',
        httpClient: FakeMatrixApi(),
        database: MockDatabase(),
      );

  @override
  String? get userID => '@alice:example.org';
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final client = _FakeClient();
  final room = _SendSpyRoom(id: '!room:example.org', client: client);
  late _FakeUploadManager uploadManager;

  setUp(() {
    uploadManager = _FakeUploadManager();
    getIt.registerSingleton(ResponsiveUtils());
    getIt.registerSingleton<UploadManager>(uploadManager);
  });

  tearDown(() async {
    room.reset();
    await getIt.reset();
  });

  Event failedEvent(Map<String, Object?> content) => Event(
    content: content,
    type: EventTypes.Message,
    eventId: 'txid-failed',
    senderId: '@alice:example.org',
    originServerTs: DateTime.fromMillisecondsSinceEpoch(1432735824653),
    status: EventStatus.error,
    room: room,
  );

  Future<void> pumpBubble(WidgetTester tester, Event event) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(400, 900);
    addTearDown(tester.view.reset);

    final isHoverNotifier = ValueNotifier<String?>(null);
    addTearDown(isHoverNotifier.dispose);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          followFakeActiveUserId(),
          driveConfigProvider.overrideWithValue(
            const DriveConfig(ssoUrl: '', ssoClientId: ''),
          ),
        ],
        child: ThemeBuilder(
          builder: (context, themeMode) => MaterialApp(
            locale: const Locale('en'),
            scrollBehavior: CustomScrollBehavior(),
            localizationsDelegates: const [
              L10n.delegate,
              GlobalMaterialLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
            ],
            supportedLocales: L10n.supportedLocales,
            theme: TwakeThemes.buildTheme(context, Brightness.light),
            home: Scaffold(
              body: Align(
                alignment: Alignment.bottomRight,
                child: MessageContentWithTimestampBuilder(
                  event: event,
                  timeline: Timeline(
                    room: room,
                    chunk: TimelineChunk(events: [event]),
                  ),
                  isHoverNotifier: isHoverNotifier,
                  listHorizontalActionMenu: const [],
                  maxWidth: 400,
                  listActions: const [],
                  selectMode: false,
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('long press on a failed video offers to send it again', (
    tester,
  ) async {
    final event = failedEvent({
      'body': 'video.mp4',
      'filename': 'video.mp4',
      'info': {'h': 720, 'mimetype': 'video/mp4', 'size': 1000, 'w': 1280},
      'msgtype': MessageTypes.Video,
    });
    await pumpBubble(tester, event);
    await tester.longPress(find.byType(MessageContentWithTimestampBuilder));
    await tester.pumpAndSettle();

    expect(find.text('Try to send again'), findsOneWidget);

    await tester.tap(find.text('Try to send again'));
    await tester.pumpAndSettle();

    expect(uploadManager.retried, [event]);
  });

  testWidgets('long press on a failed text message does not offer it', (
    tester,
  ) async {
    final event = failedEvent({'body': 'Hello', 'msgtype': MessageTypes.Text});

    await pumpBubble(tester, event);
    await tester.longPress(find.byType(MessageContentWithTimestampBuilder));
    await tester.pumpAndSettle();

    expect(find.text('Delete'), findsOneWidget);
    expect(find.text('Try to send again'), findsNothing);
  });

  Future<void> sendFailedPollAgain(WidgetTester tester) async {
    final event = Event(
      content: {'body': 'Lunch?'},
      type: PollEventContent.startType,
      eventId: 'txid-failed-poll',
      senderId: '@alice:example.org',
      originServerTs: DateTime.fromMillisecondsSinceEpoch(1432735824653),
      status: EventStatus.error,
      room: room,
    );

    await pumpBubble(tester, event);
    await tester.longPress(find.byType(MessageContentWithTimestampBuilder));
    await tester.pumpAndSettle();

    expect(find.text('Try to send again'), findsOneWidget);

    await tester.tap(find.text('Try to send again'));
    await tester.pumpAndSettle();
  }

  testWidgets('a failed poll is sent again as a poll, under the same id', (
    tester,
  ) async {
    await sendFailedPollAgain(tester);

    expect(find.byType(TwakeToast), findsNothing);
    expect(uploadManager.retried, isEmpty);
    final sent = room.sent.single;
    expect(sent.content, {'body': 'Lunch?'});
    expect(sent.type, PollEventContent.startType);
    expect(sent.txid, 'txid-failed-poll');
  });

  testWidgets('a poll that is not sent again says it could not be sent', (
    tester,
  ) async {
    room.answer = (_) async => null;

    await sendFailedPollAgain(tester);

    expect(
      tester.widget<TwakeToast>(find.byType(TwakeToast)).message,
      'The poll could not be sent',
    );
  });

  testWidgets('a poll refused again says it could not be sent', (tester) async {
    room.answer = (_) async => throw Exception('refused');

    await sendFailedPollAgain(tester);

    expect(
      tester.widget<TwakeToast>(find.byType(TwakeToast)).message,
      'The poll could not be sent',
    );
  });
}
