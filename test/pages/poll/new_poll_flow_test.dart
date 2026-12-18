import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:twake_chat/data/poll/datasources_impl/new_poll_source.provider.dart';
import 'package:twake_chat/domain/poll/entities/new_poll.dart';
import 'package:twake_chat/domain/poll/exceptions/poll_exception.dart';
import 'package:twake_chat/domain/poll/sources/new_poll_source.dart';
import 'package:twake_chat/pages/poll/new_poll_flow.dart';
import 'package:twake_chat/pages/poll/widgets/new_poll_sheet.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';
import 'package:twake_chat/widgets/twake_components/twake_icon_button.dart';

import 'widgets/poll_test_app.dart';

class _FakeNewPollSource implements NewPollSource {
  final started = <NewPoll>[];
  final shownWhenStarted = <int>[];
  var shown = 0;
  var fails = false;
  Completer<void>? gate;

  @override
  Future<void> startPoll(String roomId, NewPoll poll) async {
    shownWhenStarted.add(shown);
    await gate?.future;
    if (fails) throw PollStartFailed(roomId);
    started.add(poll);
  }
}

Future<void> _openSheet(WidgetTester tester, _FakeNewPollSource source) async {
  await tester.pumpWidget(
    PollTestApp(
      overrides: [newPollSourceProvider.overrideWithValue(source)],
      child: Consumer(
        builder: (context, ref, _) => TextButton(
          onPressed: () => const NewPollFlow().run(
            context,
            ref,
            roomId: '!room:example.org',
            showLatestMessage: () => source.shown++,
          ),
          child: const Text('open'),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
}

Future<void> _create(WidgetTester tester) async {
  await tester.enterText(find.byKey(NewPollSheet.questionKey), 'Lunch?');
  await tester.enterText(find.byKey(NewPollSheet.optionKey(0)), 'Pizza');
  await tester.enterText(find.byKey(NewPollSheet.optionKey(1)), 'Sushi');
  await tester.pump();
  await tester.tap(find.byKey(NewPollSheet.createKey));
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() => GetIt.instance.registerSingleton(ResponsiveUtils()));
  tearDownAll(() => GetIt.instance.reset());

  testWidgets('shows the latest message as the poll is sent and once sent', (
    tester,
  ) async {
    final source = _FakeNewPollSource();
    await _openSheet(tester, source);
    await _create(tester);
    expect(source.started.single.question, 'Lunch?');
    expect(source.shownWhenStarted, [1]);
    expect(source.shown, 2);
  });

  testWidgets('leaves the chat where it is when the sheet is closed', (
    tester,
  ) async {
    final source = _FakeNewPollSource();
    await _openSheet(tester, source);
    await tester.tap(find.byType(TwakeIconButton));
    await tester.pumpAndSettle();
    expect(source.shownWhenStarted, isEmpty);
    expect(source.shown, 0);
  });

  testWidgets('leaves the chat alone once the chat is left', (tester) async {
    final source = _FakeNewPollSource()..gate = Completer<void>();
    await _openSheet(tester, source);
    await _create(tester);
    await tester.pumpWidget(const SizedBox.shrink());
    source.gate?.complete();
    await tester.pumpAndSettle();
    expect(source.started, hasLength(1));
    expect(source.shown, 1);
  });

  testWidgets('says the poll could not be sent', (tester) async {
    final source = _FakeNewPollSource()..fails = true;
    await _openSheet(tester, source);
    await _create(tester);
    expect(source.shown, 1);
    expect(find.text('The poll could not be sent'), findsOneWidget);
  });
}
