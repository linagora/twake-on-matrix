import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/domain/poll/entities/new_poll.dart';
import 'package:twake_chat/domain/poll/policy/new_poll_rules.dart';

const _rules = NewPollRules();

NewPoll? _read(
  String question,
  List<String> options, {
  bool multiple = false,
}) => _rules.read(
  question: question,
  options: options,
  allowsMultipleAnswers: multiple,
);

void main() {
  test('trims the texts and drops empty options', _trims);
  test('one answer by default, every option with multiple', _maxSelections);
  test('needs a question', _needsQuestion);
  test('needs two to twenty options', _optionCount);
  test('refuses a text longer than the limit', _textLength);
  test('counts an emoji as one character, like the form', _emojiLength);
}

void _trims() {
  expect(
    _read('  Lunch? ', [' Pizza ', '', '  ', 'Sushi']),
    const NewPoll(
      question: 'Lunch?',
      options: ['Pizza', 'Sushi'],
      maxSelections: 1,
    ),
  );
}

void _maxSelections() {
  expect(_read('Q', ['A', 'B', 'C'], multiple: true)?.maxSelections, 3);
}

void _needsQuestion() {
  expect(_read('   ', ['A', 'B']), isNull);
}

void _optionCount() {
  expect(_read('Q', ['A', '']), isNull);
  expect(
    _read('Q', List.generate(NewPollRules.maxOptions, (i) => '$i')),
    isNotNull,
  );
  expect(
    _read('Q', List.generate(NewPollRules.maxOptions + 1, (i) => '$i')),
    isNull,
  );
}

void _textLength() {
  final limit = 'x' * NewPollRules.maxTextLength;
  expect(_read(limit, [limit, 'B']), isNotNull);
  expect(_read('${limit}x', ['A', 'B']), isNull);
  expect(_read('Q', ['A', '${limit}x']), isNull);
}

void _emojiLength() {
  final almost = 'x' * (NewPollRules.maxTextLength - 1);
  expect(_read('$almost👍🏽', ['A', 'B']), isNotNull);
  expect(_read('$almost👍🏽x', ['A', 'B']), isNull);
}
