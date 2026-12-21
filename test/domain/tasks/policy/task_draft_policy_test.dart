import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/domain/tasks/entities/task_draft.dart';
import 'package:twake_chat/domain/tasks/policy/task_draft_policy.dart';

TaskDraft _draft(
  String text, {
  String author = 'Alice',
  String roomName = 'Design',
}) => const TaskDraftPolicy().fromMessage(
  text: text,
  author: author,
  roomName: roomName,
  link: 'https://matrix.to/#/!room/\$event',
);

void main() {
  test('takes the first line as title and quotes the whole message', () {
    final draft = _draft('  Prepare the demo \r\nBefore Friday\n\nThanks ');
    expect(draft.title, 'Prepare the demo');
    expect(
      draft.description,
      '> Prepare the demo \n> Before Friday\n> \n> Thanks\n\n'
      'Alice · Design\n\n'
      '<https://matrix.to/#/!room/\$event>',
    );
  });

  test('a message without text leaves the title empty and keeps its link', () {
    final draft = _draft('  \n ');
    expect(draft.title, isEmpty);
    expect(
      draft.description,
      'Alice · Design\n\n<https://matrix.to/#/!room/\$event>',
    );
  });

  test('cuts a long title without splitting an emoji', () {
    final exact = 'a' * TaskDraftPolicy.maxPrefilledTitleLength;
    expect(_draft(exact).title, exact);
    const family = '👨‍👩‍👧';
    final title = _draft('${'a' * 95}$family tail').title;
    expect(title, '${'a' * 95}…');
  });

  test('cuts the quote, never the source of the message', () {
    final draft = _draft('b' * (TaskDraftPolicy.maxDescriptionLength + 10));
    expect(
      draft.description.length,
      lessThanOrEqualTo(TaskDraftPolicy.maxDescriptionLength),
    );
    expect(
      draft.description,
      endsWith('b…\n\nAlice · Design\n\n<https://matrix.to/#/!room/\$event>'),
    );
  });

  test('writes a name as plain text on one line', () {
    final draft = _draft('Hi', author: '[Bob](x)\n# *', roomName: r'a_b`c');
    expect(draft.description, contains(r'\[Bob\]\(x\) \# \* · a\_b\`c'));
  });
}
