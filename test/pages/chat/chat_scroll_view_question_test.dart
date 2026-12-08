import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:mockito/annotations.dart';
import 'package:mockito/mockito.dart' as mockito;
import 'package:scroll_to_index/scroll_to_index.dart';
import 'package:twake_chat/config/themes.dart';
import 'package:twake_chat/data/assistant/datasources_impl/assistant_source.provider.dart';
import 'package:twake_chat/di/global/get_it_initializer.dart';
import 'package:twake_chat/domain/drive/entities/drive_config.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/chat/chat.dart';
import 'package:twake_chat/pages/chat/chat_scroll_view.dart';
import 'package:twake_chat/providers/drive_config_provider.dart';
import 'package:twake_chat/utils/manager/upload_manager/upload_manager.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';
import 'package:twake_chat/widgets/matrix.dart';
import 'package:visibility_detector/visibility_detector.dart';

import '../../lenient_database.dart';
import 'chat_scroll_view_question_test.mocks.dart';

const _assistant = '@assistant:example.com';

class _Timeline extends Fake implements Timeline {
  @override
  final List<Event> events = [];

  @override
  final Map<String, Map<String, Set<Event>>> aggregatedEvents = {};

  @override
  bool get allowNewEvent => true;

  @override
  bool get isRequestingFuture => false;

  @override
  bool get canRequestFuture => false;
}

class _NoUploads extends Fake implements UploadManager {}

@GenerateNiceMocks([MockSpec<ChatController>(), MockSpec<MatrixState>()])
void main() {
  late Room room;
  late _Timeline timeline;
  late MockChatController controller;
  late AutoScrollController scrollController;
  late Completer<String?> lookup;

  setUpAll(() async => room = await getLenientRoom('!question:example.com'));

  setUp(() {
    VisibilityDetectorController.instance.updateInterval = Duration.zero;
    getIt.registerSingleton(ResponsiveUtils());
    getIt.registerSingleton<UploadManager>(_NoUploads());
    timeline = _Timeline();
    scrollController = AutoScrollController();
    controller = MockChatController();
    mockito.when(controller.timeline).thenReturn(timeline);
    mockito.when(controller.matrix).thenReturn(MockMatrixState());
    mockito.when(controller.scrollController).thenReturn(scrollController);
    mockito
        .when(controller.showScrollDownButtonNotifier)
        .thenReturn(ValueNotifier(false));
    mockito.when(controller.focusHover).thenReturn(ValueNotifier(null));
    mockito
        .when(controller.highlightedEventIdNotifier)
        .thenReturn(ValueNotifier(null));
    mockito.when(controller.isEventVisible(mockito.any)).thenReturn(true);
  });

  tearDown(() async => getIt.reset());

  Event message(int minute, {bool isQuestion = false}) => Event(
    senderId: _assistant,
    type: EventTypes.Message,
    room: room,
    eventId: '\$m$minute',
    status: EventStatus.synced,
    content: {
      'msgtype': MessageTypes.Text,
      'body': 'message $minute',
      if (isQuestion)
        'app.twake.assistant.question': {
          'id': 'q1',
          'expires_ts': DateTime.now()
              .add(const Duration(hours: 1))
              .millisecondsSinceEpoch,
        },
    },
    originServerTs: DateTime.now().subtract(Duration(minutes: 100 - minute)),
  );

  Future<void> pumpChat(WidgetTester tester) => tester.pumpWidget(
    ProviderScope(
      retry: (_, _) => null,
      overrides: [
        myAssistantUserIdProvider(
          room.client.userID!,
        ).overrideWith((ref) => lookup.future),
        driveConfigProvider.overrideWithValue(
          const DriveConfig(ssoUrl: '', ssoClientId: ''),
        ),
      ],
      child: Builder(
        builder: (context) => MaterialApp(
          localizationsDelegates: L10n.localizationsDelegates,
          supportedLocales: L10n.supportedLocales,
          theme: TwakeThemes.buildTheme(context, Brightness.light),
          home: Scaffold(
            body: ChatScrollView(
              events: List.of(timeline.events),
              controller: controller,
              constraints: const BoxConstraints(maxWidth: 800),
            ),
          ),
        ),
      ),
    ),
  );

  Future<void> receiveQuestion(WidgetTester tester) async {
    lookup = Completer();
    timeline.events.addAll([for (var i = 20; i > 0; i--) message(i)]);
    await pumpChat(tester);
    await tester.pumpAndSettle();
    timeline.events.insert(0, message(50, isQuestion: true));
    await pumpChat(tester);
    await tester.pumpAndSettle();
  }

  double belowTheScreen() =>
      scrollController.position.maxScrollExtent -
      scrollController.position.pixels;

  testWidgets('keeps the answers of a live question on screen', (tester) async {
    await receiveQuestion(tester);
    expect(belowTheScreen(), 0);

    lookup.complete(_assistant);
    await tester.pumpAndSettle();

    expect(find.text('Yes'), findsOneWidget);
    expect(belowTheScreen(), 0);
  });

  testWidgets('does not move a user who has scrolled up', (tester) async {
    await receiveQuestion(tester);
    scrollController.jumpTo(scrollController.position.pixels - 100);
    await tester.pumpAndSettle();
    final read = scrollController.position.pixels;

    lookup.complete(_assistant);
    await tester.pumpAndSettle();

    expect(find.text('Yes', skipOffstage: false), findsOneWidget);
    expect(scrollController.position.pixels, read);
  });

  testWidgets('ignores a lookup that ends as the chat closes', (tester) async {
    await receiveQuestion(tester);
    scrollController.jumpTo(scrollController.position.pixels - 1);
    await tester.pumpAndSettle();

    lookup.complete(_assistant);
    await tester.idle();
    await tester.pumpWidget(const SizedBox());

    expect(tester.takeException(), isNull);
  });
}
