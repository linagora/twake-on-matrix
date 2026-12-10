import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mockito/annotations.dart';
import 'package:matrix/matrix.dart';
import 'package:mockito/mockito.dart' as mockito;
import 'package:twake_chat/pages/assistant/widgets/assistant_question_answers.dart';
import 'package:twake_chat/pages/chat/chat.dart';
import 'package:twake_chat/pages/chat/chat_event_list_item.dart';
import 'package:twake_chat/widgets/matrix.dart';

import '../../lenient_database.dart';
import 'chat_event_list_item_question_test.mocks.dart';

class _FakeTimeline extends Fake implements Timeline {
  @override
  final List<Event> events = [];

  @override
  final Map<String, Map<String, Set<Event>>> aggregatedEvents = {};

  @override
  bool get allowNewEvent => false;
}

class _Controller extends Fake implements ChatController {
  _Controller({this.isThread = false, this.selectMode = false});

  @override
  final bool isThread;

  @override
  final bool selectMode;

  @override
  final Timeline timeline = _FakeTimeline();

  @override
  String toString({DiagnosticLevel minLevel = DiagnosticLevel.info}) =>
      '_Controller';
}

Future<void> _pumpItem(
  WidgetTester tester,
  Event event, {
  _Controller? controller,
}) async {
  final item = ChatEventListItem(
    controller: controller ?? _Controller(),
    event: event,
    index: 0,
    constraints: const BoxConstraints(),
  );
  await tester.pumpWidget(
    ProviderScope(
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: item.withAssistantQuestion(const Text('message')),
      ),
    ),
  );
  expect(find.text('message'), findsOneWidget);
}

Future<void> _buildsItsRowWithTheAnswers(
  WidgetTester tester,
  Event event,
) async {
  final controller = MockChatController();
  mockito.when(controller.isEventVisible(event)).thenReturn(true);
  mockito.when(controller.matrix).thenReturn(MockMatrixState());
  mockito.when(controller.timeline).thenReturn(_FakeTimeline());
  final item = ChatEventListItem(
    controller: controller,
    event: event,
    index: 0,
    constraints: const BoxConstraints(),
  );
  late Widget row;

  await tester.pumpWidget(
    Builder(
      builder: (context) {
        row = item.build(context);
        return const SizedBox();
      },
    ),
  );

  expect(row, isA<Consumer>());
}

@GenerateNiceMocks([MockSpec<ChatController>(), MockSpec<MatrixState>()])
void main() {
  late Room room;

  setUpAll(() async => room = await getLenientRoom('!question:example.com'));

  Event message({String? senderId, bool marked = true}) => Event(
    senderId: senderId ?? '@assistant:example.com',
    type: EventTypes.Message,
    room: room,
    eventId: r'$q',
    status: EventStatus.synced,
    content: {
      'msgtype': MessageTypes.Text,
      'body': 'Open the app?',
      if (marked) 'app.twake.assistant.question': {'id': 'q1', 'expires_ts': 1},
    },
    originServerTs: DateTime.utc(2026, 12, 8),
  );

  final answers = find.byType(AssistantQuestionAnswers);

  testWidgets('puts the answers under a marked message', (tester) async {
    await _pumpItem(tester, message());

    expect(
      tester.getTopLeft(answers).dy,
      greaterThanOrEqualTo(tester.getBottomLeft(find.text('message')).dy),
    );
  });

  testWidgets('adds nothing to an unmarked message', (tester) async {
    await _pumpItem(tester, message(marked: false));

    expect(answers, findsNothing);
  });

  testWidgets('adds nothing to an own marked message', (tester) async {
    await _pumpItem(tester, message(senderId: room.client.userID));

    expect(answers, findsNothing);
  });

  testWidgets('adds nothing in a thread', (tester) async {
    await _pumpItem(tester, message(), controller: _Controller(isThread: true));

    expect(answers, findsNothing);
  });

  testWidgets('adds nothing while messages are selected', (tester) async {
    await _pumpItem(
      tester,
      message(),
      controller: _Controller(selectMode: true),
    );

    expect(answers, findsNothing);
  });

  testWidgets(
    'builds its row with the answers',
    (tester) => _buildsItsRowWithTheAnswers(tester, message()),
  );
}
