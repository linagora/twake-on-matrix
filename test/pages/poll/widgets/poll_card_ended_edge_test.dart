import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/domain/poll/entities/poll.dart';
import 'package:twake_chat/domain/poll/entities/poll_option.dart';
import 'package:twake_chat/domain/poll/entities/poll_response.dart';
import 'package:twake_chat/domain/poll/entities/poll_start.dart';
import 'package:twake_chat/domain/poll/entities/poll_votes_load.dart';
import 'package:twake_chat/domain/poll/policy/poll_tally.dart';
import 'package:twake_chat/pages/poll/widgets/poll_card.dart';
import 'package:twake_chat/pages/poll/widgets/poll_style.dart';

import '../../../domain/poll/poll_fixtures.dart';
import 'poll_test_app.dart';

const _f = PollFixtures();
const _tally = PollTally();

Future<void> _pump(
  WidgetTester tester,
  Poll poll, {
  Brightness brightness = Brightness.light,
  double textScale = 1,
}) async {
  await tester.pumpWidget(
    PollTestApp(
      child: Theme(
        data: ThemeData(brightness: brightness),
        child: Builder(
          builder: (context) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(textScale)),
            child: SingleChildScrollView(
              child: PollCard(
                poll: poll,
                textColor: Colors.black,
                endOfBubbleWidget: const SizedBox.shrink(),
                onChoose: (_) {},
                onTapEnded: () {},
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

PollStart _start({
  required List<PollOption> options,
  int maxSelections = 1,
  bool isDisclosed = true,
}) => PollStart(
  creatorId: PollFixtures.alice,
  question: 'Lunch?',
  options: options,
  maxSelections: maxSelections,
  isDisclosed: isDisclosed,
);

Poll _ended(PollStart start, List<PollResponse> responses) => _tally.read(
  _f.snapshot(start: start, responses: responses, validEndTimes: [_f.at(5)]),
);

List<PollOption> _options(int count, {String? text}) => [
  for (var i = 0; i < count; i++)
    PollOption(id: 'o$i', text: text ?? 'Answer $i'),
];

Finder _option(String id) => find.byKey(ValueKey('poll_option_$id'));

Finder _barOf(String id) => find.descendant(
  of: _option(id),
  matching: find.byType(FractionallySizedBox),
);

Finder _anyBar() => find.byType(FractionallySizedBox);

FontWeight? _weightOf(WidgetTester tester, String text) =>
    tester.widget<Text>(find.text(text)).style?.fontWeight;

double _contrast(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  final hi = la > lb ? la : lb;
  final lo = la > lb ? lb : la;
  return (hi + 0.05) / (lo + 0.05);
}

void main() {
  testWidgets('no votes: empty bars, nothing bold', _noVotes);
  testWidgets('one voter for every answer: full bars, all bold', _votedAll);
  testWidgets('an open poll with hidden results has no bars', _openHidden);
  testWidgets('20 answers each get a bar of their share', _twentyAnswers);
  testWidgets('a very long answer keeps the bar the height of its row', _long);
  testWidgets('large text lays the ended card out without overflow', _large);
  testWidgets(
    'an ended bar keeps the label readable in both modes',
    _contrastOk,
  );
  testWidgets('a bar never exceeds its row when the tally is odd', _oddTally);
}

Future<void> _noVotes(WidgetTester tester) async {
  await _pump(tester, _ended(_start(options: _options(3)), const []));
  expect(find.text('Final results · No votes'), findsOneWidget);
  expect(tester.widget<FractionallySizedBox>(_barOf('o0')).widthFactor, 0);
  for (var i = 0; i < 3; i++) {
    expect(_weightOf(tester, 'Answer $i'), isNot(FontWeight.bold));
  }
}

Future<void> _votedAll(WidgetTester tester) async {
  await _pump(
    tester,
    _ended(_start(options: _options(3), maxSelections: 3), [
      _f.response(PollFixtures.bob, ['o0', 'o1', 'o2'], 0),
    ]),
  );
  expect(find.text('Final results · 1 vote'), findsOneWidget);
  for (var i = 0; i < 3; i++) {
    expect(tester.widget<FractionallySizedBox>(_barOf('o$i')).widthFactor, 1);
    expect(_weightOf(tester, 'Answer $i'), FontWeight.bold);
  }
}

Future<void> _openHidden(WidgetTester tester) async {
  await _pump(
    tester,
    _tally.read(
      _f.snapshot(
        start: _start(options: _options(3), isDisclosed: false),
        responses: [
          _f.response(PollFixtures.bob, ['o0'], 0),
        ],
      ),
    ),
  );
  expect(_anyBar(), findsNothing);
  expect(_weightOf(tester, 'Answer 0'), isNot(FontWeight.bold));
}

Future<void> _twentyAnswers(WidgetTester tester) async {
  tester.view.physicalSize = const Size(800, 4000);
  addTearDown(tester.view.resetPhysicalSize);
  await _pump(
    tester,
    _ended(_start(options: _options(20)), [
      for (var i = 0; i < 4; i++)
        _f.response('@user$i:example.com', ['o${i % 2}'], 0),
    ]),
  );
  expect(_anyBar(), findsNWidgets(20));
  expect(tester.widget<FractionallySizedBox>(_barOf('o0')).widthFactor, 0.5);
  expect(tester.widget<FractionallySizedBox>(_barOf('o19')).widthFactor, 0);
  expect(_weightOf(tester, 'Answer 0'), FontWeight.bold);
  expect(_weightOf(tester, 'Answer 1'), FontWeight.bold);
  expect(_weightOf(tester, 'Answer 2'), isNot(FontWeight.bold));
  expect(tester.takeException(), isNull);
}

Future<void> _long(WidgetTester tester) async {
  final text = List.filled(40, 'extraordinarily').join(' ');
  await _pump(
    tester,
    _ended(_start(options: _options(2, text: text)), [
      _f.response(PollFixtures.bob, ['o0'], 0),
    ]),
  );
  expect(tester.takeException(), isNull);
  expect(
    tester.getSize(_barOf('o0')).height,
    tester.getSize(_option('o0')).height,
  );
  expect(tester.getSize(_option('o0')).height, greaterThan(100));
}

Future<void> _large(WidgetTester tester) async {
  await _pump(
    tester,
    _ended(_start(options: _options(3, text: 'A fairly long answer text')), [
      _f.response(PollFixtures.bob, ['o0'], 0),
    ]),
    textScale: 2.5,
  );
  expect(tester.takeException(), isNull);
  expect(find.text('Final results · 1 vote'), findsOneWidget);
  expect(
    tester.getSize(_barOf('o0')).height,
    tester.getSize(_option('o0')).height,
  );
}

Future<void> _contrastOk(WidgetTester tester) async {
  for (final brightness in Brightness.values) {
    final style = brightness == Brightness.dark
        ? PollStyle.dark
        : PollStyle.light;
    final bar = Color.alphaBlend(style.endedBar, style.endedBackground);
    expect(_contrast(style.ink.label, bar), greaterThanOrEqualTo(4.5));
    expect(_contrast(style.ink.accent, bar), greaterThanOrEqualTo(3));
    await _pump(
      tester,
      _ended(_start(options: _options(2)), [
        _f.response(PollFixtures.bob, ['o0'], 0),
      ]),
      brightness: brightness,
    );
    expect(tester.takeException(), isNull);
  }
}

Future<void> _oddTally(WidgetTester tester) async {
  final poll = _ended(_start(options: _options(2)), [
    _f.response(PollFixtures.bob, ['o0'], 0),
    _f.response(PollFixtures.carol, ['o0'], 0),
  ]).copyWith(totalVotes: 1, votesLoad: PollVotesLoad.complete);
  await _pump(tester, poll);
  expect(
    tester.widget<FractionallySizedBox>(_barOf('o0')).widthFactor,
    lessThanOrEqualTo(1),
  );
}
