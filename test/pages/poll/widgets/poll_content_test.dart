import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/data/poll/datasources_impl/poll_source.provider.dart';
import 'package:twake_chat/di/global/get_it_initializer.dart';
import 'package:twake_chat/domain/poll/entities/poll_ref.dart';
import 'package:twake_chat/domain/poll/exceptions/poll_exception.dart';
import 'package:twake_chat/pages/poll/poll_send_state.dart';
import 'package:twake_chat/pages/poll/widgets/poll_content.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';

import '../../../domain/poll/poll_fixtures.dart';
import '../fake_poll_source.dart';
import 'poll_test_app.dart';

const _f = PollFixtures();
const _ref = PollRef(roomId: '!room:example.com', pollEventId: r'$poll');

Future<FakePollSource> _pump(
  WidgetTester tester, {
  PollSendState sendState = PollSendState.sent,
  String? removedNotice,
  VoidCallback? onSelectMessage,
}) async {
  final source = FakePollSource();
  await tester.pumpWidget(
    PollTestApp(
      overrides: [pollSourceProvider.overrideWithValue(source)],
      child: PollContent(
        pollRef: _ref,
        sendState: sendState,
        textColor: Colors.black,
        endOfBubbleWidget: const SizedBox.shrink(),
        removedNotice: removedNotice,
        onSelectMessage: onSelectMessage,
      ),
    ),
  );
  return source;
}

void main() {
  setUpAll(() {
    if (!getIt.isRegistered<ResponsiveUtils>()) {
      getIt.registerSingleton(ResponsiveUtils());
    }
  });

  testWidgets('shows the poll once its snapshot arrives', _showsPoll);
  testWidgets('sends the vote of a pressed option', _votes);
  testWidgets('shows a message when the vote fails', _voteFails);
  testWidgets('says the poll cannot be shown when it fails to load', _fails);
  testWidgets('waits while the poll is being sent', _sending);
  testWidgets(
    'says the poll could not be sent when sending fails',
    _sendFailed,
  );
  testWidgets('shows only the removed notice of a deleted poll', _removed);
  testWidgets('a pressed option selects the message when asked to', _selects);
}

Future<void> _removed(WidgetTester tester) async {
  final source = await _pump(tester, removedNotice: 'Removed by Alice');
  source.snapshots.add(_f.snapshot());
  await tester.pump();
  expect(find.text('Removed by Alice'), findsOneWidget);
  expect(find.text('Lunch?'), findsNothing);
}

Future<void> _selects(WidgetTester tester) async {
  var selected = 0;
  final source = await _pump(tester, onSelectMessage: () => selected++);
  source.snapshots.add(_f.snapshot());
  await tester.pump();
  await tester.tap(find.text('Pizza'));
  await tester.pump();
  expect(selected, 1);
  expect(source.votes, isEmpty);
}

Future<void> _showsPoll(WidgetTester tester) async {
  final source = await _pump(tester);
  source.snapshots.add(_f.snapshot());
  await tester.pump();
  expect(find.text('Lunch?'), findsOneWidget);
}

Future<void> _votes(WidgetTester tester) async {
  final source = await _pump(tester);
  source.snapshots.add(_f.snapshot());
  await tester.pump();
  await tester.tap(find.byKey(const ValueKey('poll_option_sushi')));
  await tester.pump();
  expect(source.votes, [
    ['sushi'],
  ]);
}

Future<void> _voteFails(WidgetTester tester) async {
  final source = await _pump(tester);
  source.snapshots.add(_f.snapshot());
  await tester.pump();
  source.failure = const PollVoteFailed(_ref);
  await tester.tap(find.byKey(const ValueKey('poll_option_sushi')));
  await tester.pump();
  await tester.pump();
  expect(find.text('Your vote could not be sent'), findsOneWidget);
  expect(source.votes, isEmpty);
}

Future<void> _fails(WidgetTester tester) async {
  final source = await _pump(tester);
  source.snapshots.addError(const PollNotFound(_ref));
  await tester.pump();
  expect(find.text('This poll cannot be shown'), findsOneWidget);
}

Future<void> _sending(WidgetTester tester) async {
  final source = await _pump(tester, sendState: PollSendState.sending);
  source.snapshots.add(_f.snapshot());
  await tester.pump();
  expect(find.byType(CircularProgressIndicator), findsOneWidget);
  expect(find.text('Lunch?'), findsNothing);
}

Future<void> _sendFailed(WidgetTester tester) async {
  final source = await _pump(tester, sendState: PollSendState.failed);
  source.snapshots.add(_f.snapshot());
  await tester.pump();
  expect(find.text('The poll could not be sent'), findsOneWidget);
  expect(find.byIcon(Icons.error_outline), findsOneWidget);
  expect(find.byType(CircularProgressIndicator), findsNothing);
  expect(find.text('Lunch?'), findsNothing);
}
