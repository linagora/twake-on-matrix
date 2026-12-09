import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:twake_chat/domain/poll/entities/poll.dart';
import 'package:twake_chat/domain/poll/entities/poll_response.dart';
import 'package:twake_chat/domain/poll/entities/poll_votes_load.dart';
import 'package:twake_chat/domain/poll/policy/poll_tally.dart';
import 'package:twake_chat/pages/poll/widgets/poll_card.dart';
import 'package:twake_chat/pages/poll/widgets/poll_style.dart';

import '../../../domain/poll/poll_fixtures.dart';
import '../../../utils/app_theme.dart';
import 'poll_test_app.dart';

const _f = PollFixtures();
const _tally = PollTally();
PollStyle _rows(WidgetTester tester) =>
    PollStyle.of(tester.element(find.byType(PollCard)));

Future<List<String>> _pump(
  WidgetTester tester,
  Poll poll, {
  bool reduceMotion = false,
  Brightness brightness = Brightness.light,
}) async {
  final chosen = <String>[];
  final theme = await appThemeOf(tester, brightness);
  await tester.pumpWidget(
    PollTestApp(
      theme: theme,
      child: Builder(
        builder: (context) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(disableAnimations: reduceMotion),
          child: PollCard(
            poll: poll,
            textColor: Colors.black,
            endOfBubbleWidget: const SizedBox.shrink(),
            onChoose: chosen.add,
          ),
        ),
      ),
    ),
  );
  return chosen;
}

Poll _read({
  List<PollResponse> responses = const [],
  bool isDisclosed = true,
  int maxSelections = 1,
}) => _tally.read(
  _f.snapshot(
    start: _f.start(isDisclosed: isDisclosed, maxSelections: maxSelections),
    responses: responses,
  ),
);

List<PollResponse> _myVote(String optionId) => [
  _f.response(PollFixtures.alice, [optionId], 1),
];

Finder _option(String optionId) =>
    find.byKey(ValueKey('poll_option_$optionId'));

Color? _optionColor(WidgetTester tester, String optionId) => tester
    .widget<Material>(
      find
          .ancestor(of: _option(optionId), matching: find.byType(Material))
          .first,
    )
    .color;

void main() {
  testWidgets('shows the question under the poll label', _header);
  testWidgets('shows the votes and reports a pressed option', _votes);
  testWidgets('hides the results of an undisclosed open poll', _hidden);
  testWidgets('an ended poll shows its results and takes no vote', _ended);
  testWidgets('says when I may not vote', _cannotVote);
  testWidgets('says the votes are loading and takes no vote', _loading);
  testWidgets('says when not all votes could be loaded', _incomplete);
  testWidgets('keeps the ended label when votes are missing', _endedIncomplete);
  testWidgets('fills my option and outlines the others', _chosenColors);
  testWidgets('checks only my option', _check);
  testWidgets('describes an option to a screen reader', _semantics);
  testWidgets('describes a multiple answer option as checked', _multiple);
  testWidgets('fills my option at once when motion is reduced', _reduced);
}

Future<void> _header(WidgetTester tester) async {
  await _pump(tester, _read());
  expect(find.text('Poll'), findsOneWidget);
  expect(find.text('Lunch?'), findsOneWidget);
  expect(
    tester.getTopLeft(find.text('Poll')).dy,
    lessThan(tester.getTopLeft(find.text('Lunch?')).dy),
  );
}

Future<void> _votes(WidgetTester tester) async {
  final chosen = await _pump(
    tester,
    _read(
      responses: [
        _f.response(PollFixtures.bob, ['sushi'], 1),
      ],
    ),
  );
  expect(find.text('1 vote'), findsOneWidget);
  expect(find.text('1'), findsOneWidget);
  expect(find.text('0'), findsNWidgets(2));
  await tester.tap(_option('pizza'));
  expect(chosen, ['pizza']);
}

Future<void> _hidden(WidgetTester tester) async {
  await _pump(tester, _read(isDisclosed: false));
  expect(find.text('Results show when the poll ends'), findsOneWidget);
  expect(find.text('0'), findsNothing);
}

Future<void> _ended(WidgetTester tester) async {
  final chosen = await _pump(
    tester,
    _tally.read(
      _f.snapshot(
        start: _f.start(isDisclosed: false),
        validEndTimes: [_f.at(1)],
      ),
    ),
  );
  expect(find.text('Poll ended · No votes'), findsOneWidget);
  await tester.tap(_option('pizza'));
  expect(chosen, isEmpty);
}

Future<void> _cannotVote(WidgetTester tester) async {
  await _pump(
    tester,
    _tally.read(_f.snapshot().copyWith(userMayRespond: false)),
  );
  expect(find.text('You cannot vote in this room'), findsOneWidget);
}

Future<void> _chosenColors(WidgetTester tester) async {
  for (final (brightness, tokens) in [
    (Brightness.light, TwakeUiColors.light),
    (Brightness.dark, TwakeUiColors.dark),
  ]) {
    await _pump(
      tester,
      _read(responses: _myVote('sushi')),
      brightness: brightness,
    );
    await tester.pumpAndSettle();
    // An option I did not choose stays on the paper of the mode.
    expect(_optionColor(tester, 'pizza'), tokens.background.paper);
    // The one I chose is tinted: neither paper nor the idle colour.
    final chosen = _optionColor(tester, 'sushi');
    expect(chosen, _rows(tester).rows.chosen.background);
    expect(chosen, isNot(tokens.background.paper));
  }
}

Future<void> _check(WidgetTester tester) async {
  await _pump(tester, _read(responses: _myVote('sushi')));
  expect(find.byIcon(Icons.check_rounded), findsOneWidget);
  expect(
    find.descendant(
      of: _option('sushi'),
      matching: find.byIcon(Icons.check_rounded),
    ),
    findsOneWidget,
  );
}

Future<void> _semantics(WidgetTester tester) async {
  await _pump(tester, _read(responses: _myVote('pizza')));
  expect(
    tester.getSemantics(_option('pizza')),
    containsSemantics(
      label: 'Pizza',
      value: '1 vote, Option 1 of 3',
      isButton: true,
      isSelected: true,
    ),
  );
}

Future<void> _multiple(WidgetTester tester) async {
  await _pump(tester, _read(maxSelections: 2, responses: _myVote('salad')));
  expect(
    tester.getSemantics(_option('salad')),
    containsSemantics(label: 'Salad', isChecked: true),
  );
}

Future<void> _reduced(WidgetTester tester) async {
  await _pump(tester, _read(), reduceMotion: true);
  await _pump(tester, _read(responses: _myVote('sushi')), reduceMotion: true);
  await tester.pump();
  expect(_optionColor(tester, 'sushi'), _rows(tester).rows.chosen.background);
}

Poll _withVotesLoad(PollVotesLoad votesLoad) => _tally.read(
  _f
      .snapshot(
        responses: [
          _f.response(PollFixtures.bob, ['sushi'], 1),
        ],
      )
      .copyWith(votesLoad: votesLoad),
);

Future<void> _loading(WidgetTester tester) async {
  final chosen = await _pump(tester, _withVotesLoad(PollVotesLoad.loading));
  expect(find.text('Loading votes…'), findsOneWidget);
  expect(find.text('1 vote'), findsNothing);
  expect(find.text('1'), findsNothing);
  expect(find.text('You cannot vote in this room'), findsNothing);
  await tester.tap(_option('pizza'));
  expect(chosen, isEmpty);
}

Future<void> _incomplete(WidgetTester tester) async {
  final chosen = await _pump(tester, _withVotesLoad(PollVotesLoad.incomplete));
  expect(find.text('Not all votes could be loaded'), findsOneWidget);
  expect(find.text('1 vote'), findsNothing);
  expect(find.text('1'), findsNothing);
  expect(find.text('You cannot vote in this room'), findsNothing);
  await tester.tap(_option('pizza'));
  expect(chosen, isEmpty);
}

Future<void> _endedIncomplete(WidgetTester tester) async {
  final snapshot = _f.snapshot(validEndTimes: [_f.at(1)]);
  await _pump(
    tester,
    _tally.read(snapshot.copyWith(votesLoad: PollVotesLoad.incomplete)),
  );
  expect(
    find.text('Poll ended · Not all votes could be loaded'),
    findsOneWidget,
  );
}
