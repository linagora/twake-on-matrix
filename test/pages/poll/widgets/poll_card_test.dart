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
const _endedTap = 'ended poll tapped';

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
            onTapEnded: () => chosen.add(_endedTap),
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
  testWidgets('an ended poll says so in its label', _endedHeader);
  testWidgets('an ended poll shows its final results', _finalResults);
  testWidgets('ended answers drop the outline and the empty ring', _plain);
  testWidgets('an ended answer bar follows its share of the votes', _bars);
  testWidgets('the leading ended answers are bold, ties included', _leaders);
  testWidgets('an ended poll without its votes shows no bars', _noBars);
  testWidgets('a tap on an ended answer explains instead of voting', _tapEnd);
  testWidgets('an open poll keeps its outline, ring and no bar', _openLook);
  testWidgets('a screen reader hears an ended answer as no button', _endedA11y);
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
  expect(find.text('Final results · No votes'), findsOneWidget);
  await tester.tap(_option('pizza'));
  expect(chosen, [_endedTap]);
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
  expect(find.text('Poll ended'), findsOneWidget);
  expect(find.text('Not all votes could be loaded'), findsOneWidget);
}

Poll _ended3Votes({int maxSelections = 1}) => _tally.read(
  _f.snapshot(
    start: _f.start(maxSelections: maxSelections),
    responses: [
      _f.response(PollFixtures.alice, ['sushi'], 0),
      _f.response(PollFixtures.bob, ['sushi'], 0),
      _f.response(PollFixtures.carol, ['pizza'], 0),
    ],
    validEndTimes: [_f.at(5)],
  ),
);

Poll _endedTie() => _tally.read(
  _f.snapshot(
    responses: [
      _f.response(PollFixtures.bob, ['sushi'], 0),
      _f.response(PollFixtures.carol, ['pizza'], 0),
    ],
    validEndTimes: [_f.at(5)],
  ),
);

Finder _bar(String optionId) => find.descendant(
  of: _option(optionId),
  matching: find.byType(FractionallySizedBox),
);

bool _hasRing(Widget widget) =>
    widget is Container &&
    widget.decoration is BoxDecoration &&
    (widget.decoration! as BoxDecoration).border != null;

Finder _ring(String optionId) => find.descendant(
  of: _option(optionId),
  matching: find.byWidgetPredicate(_hasRing),
);

BorderSide _optionSide(WidgetTester tester, String optionId) =>
    (tester
                .widget<Material>(
                  find
                      .ancestor(
                        of: _option(optionId),
                        matching: find.byType(Material),
                      )
                      .first,
                )
                .shape!
            as RoundedRectangleBorder)
        .side;

FontWeight? _weightOf(WidgetTester tester, String text) =>
    tester.widget<Text>(find.text(text)).style?.fontWeight;

Future<void> _endedHeader(WidgetTester tester) async {
  await _pump(tester, _ended3Votes());
  expect(find.text('Poll ended'), findsOneWidget);
  expect(find.text('Poll'), findsNothing);
  expect(find.byIcon(Icons.flag_rounded), findsOneWidget);
  expect(find.byIcon(Icons.bar_chart_rounded), findsNothing);
}

Future<void> _finalResults(WidgetTester tester) async {
  await _pump(tester, _ended3Votes());
  expect(find.text('Final results · 3 votes'), findsOneWidget);
}

Future<void> _plain(WidgetTester tester) async {
  await _pump(tester, _ended3Votes());
  await tester.pumpAndSettle();
  for (final id in ['pizza', 'sushi', 'salad']) {
    expect(_optionSide(tester, id), BorderSide.none);
  }
  expect(_ring('pizza'), findsNothing);
  expect(_ring('salad'), findsNothing);
  expect(
    find.descendant(
      of: _option('sushi'),
      matching: find.byIcon(Icons.check_rounded),
    ),
    findsOneWidget,
  );
}

Future<void> _bars(WidgetTester tester) async {
  await _pump(tester, _ended3Votes());
  double share(String id) =>
      tester.widget<FractionallySizedBox>(_bar(id)).widthFactor!;
  expect(share('sushi'), closeTo(2 / 3, 1e-9));
  expect(share('pizza'), closeTo(1 / 3, 1e-9));
  expect(share('salad'), 0);
  expect(
    tester.getSize(_bar('sushi')).width,
    closeTo(tester.getSize(_option('sushi')).width * 2 / 3, 1),
  );
}

Future<void> _leaders(WidgetTester tester) async {
  await _pump(tester, _endedTie());
  expect(_weightOf(tester, 'Sushi'), FontWeight.bold);
  expect(_weightOf(tester, 'Pizza'), FontWeight.bold);
  expect(_weightOf(tester, 'Salad'), isNot(FontWeight.bold));
}

Future<void> _noBars(WidgetTester tester) async {
  final snapshot = _f.snapshot(
    responses: [
      _f.response(PollFixtures.bob, ['sushi'], 0),
    ],
    validEndTimes: [_f.at(5)],
  );
  await _pump(
    tester,
    _tally.read(snapshot.copyWith(votesLoad: PollVotesLoad.incomplete)),
  );
  expect(find.byType(FractionallySizedBox), findsNothing);
  expect(_weightOf(tester, 'Sushi'), isNot(FontWeight.bold));
}

Future<void> _tapEnd(WidgetTester tester) async {
  final chosen = await _pump(tester, _ended3Votes());
  await tester.tap(_option('salad'));
  expect(chosen, [_endedTap]);
}

Future<void> _openLook(WidgetTester tester) async {
  await _pump(tester, _read(responses: _myVote('sushi')));
  await tester.pumpAndSettle();
  expect(find.text('Poll'), findsOneWidget);
  expect(find.byType(FractionallySizedBox), findsNothing);
  expect(_ring('pizza'), findsOneWidget);
  expect(_optionSide(tester, 'pizza').width, PollStyle.rowBorderWidth);
  expect(_weightOf(tester, 'Sushi'), isNot(FontWeight.bold));
}

Future<void> _endedA11y(WidgetTester tester) async {
  await _pump(tester, _ended3Votes());
  expect(
    tester.getSemantics(_option('sushi')),
    containsSemantics(
      label: 'Sushi',
      value: '2 votes, Option 2 of 3',
      isButton: false,
      isEnabled: false,
      isSelected: true,
      hasTapAction: false,
    ),
  );
  expect(find.bySemanticsLabel('Poll ended'), findsOneWidget);
}
