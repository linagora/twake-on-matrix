import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/domain/tasks/policy/task_link_policy.dart';

void main() {
  const policy = TaskLinkPolicy();
  final tasksUrl = Uri.parse('https://tasks.example.com');

  List<String> keysIn(String text) => [
    for (final link in policy.linksIn(text, tasksUrl: tasksUrl)) link.taskKey,
  ];

  group('TaskLinkPolicy.linksIn', () {
    test('reads the board and the key of a task link', () {
      final link = policy
          .linksIn(
            'See https://tasks.example.com/boards/b1?task=DEMO-1.',
            tasksUrl: tasksUrl,
          )
          .single;

      expect(link.boardId, 'b1');
      expect(link.taskKey, 'DEMO-1');
      expect(
        link.url,
        Uri.parse('https://tasks.example.com/boards/b1?task=DEMO-1'),
      );
    });

    test('ignores another host, port or scheme with the same path', () {
      expect(
        keysIn(
          'https://tasks.example.com.evil.org/boards/b1?task=A-1 '
          'https://tasks.example.com:8443/boards/b1?task=A-2 '
          'http://tasks.example.com/boards/b1?task=A-3 '
          'https://tasks.example.com@evil.org/boards/b1?task=A-4',
        ),
        isEmpty,
      );
    });

    test('ignores a link of Tasks that names no task', () {
      expect(
        keysIn(
          'https://tasks.example.com/boards/b1 '
          'https://tasks.example.com/boards/b1?task= '
          'https://tasks.example.com/boards//?task=A-1 '
          'https://tasks.example.com/boards/b1/x?task=A-1 '
          'https://tasks.example.com/?task=A-1',
        ),
        isEmpty,
      );
    });

    test('keeps the first three tasks, each once', () {
      final text = [
        for (final key in ['A-1', 'A-1', 'A-2', 'A-3', 'A-4'])
          'https://tasks.example.com/boards/b1?task=$key',
      ].join('\n');

      expect(keysIn(text), ['A-1', 'A-2', 'A-3']);
    });

    test('skips a link that cannot be decoded', () {
      expect(
        keysIn(
          'https://tasks.example.com/boards/%FF?task=A-1 '
          'https://tasks.example.com/boards/b1?task=%FF',
        ),
        isEmpty,
      );
    });
  });

  test('hasTaskShape does not depend on the host', () {
    expect(policy.hasTaskShape('https://any.org/boards/b1?task=A-1'), isTrue);
    expect(policy.hasTaskShape('https://any.org/boards/b1'), isFalse);
    expect(policy.hasTaskShape(null), isFalse);
  });
}
