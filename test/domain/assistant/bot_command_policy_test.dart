import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/domain/assistant/entities/bot_command.dart';
import 'package:twake_chat/domain/assistant/policy/bot_command_policy.dart';

const _policy = BotCommandPolicy();

const _bot = '@bot_alice:example.com';

BotCommand _command(String syntax) => BotCommand(
  botId: _bot,
  name: syntax.split(' ').first,
  syntax: syntax,
  description: '',
);

Object? _sentCommand(String text, BotCommand command, {int maxLength = 1000}) =>
    _policy.messageFor(text, [
      command,
    ], maxLength: maxLength)?.content['org.matrix.msc4332.command'];

void main() {
  test('the assistant named after the user', () {
    expect(
      _policy.assistantIdNamedAfter('@alice:example.com:8448'),
      '@bot_alice:example.com:8448',
    );
  });

  test('the name typed after a slash, in lower case', () {
    expect(_policy.typedName('/Set-Home now'), 'set-home');
    expect(_policy.typedName('/status\nplease'), 'status');
    expect(_policy.typedName('/status'), 'status');
    expect(_policy.typedName('//status'), isNull);
    expect(_policy.typedName('/ status'), isNull);
    expect(_policy.typedName('say /status'), isNull);
    expect(_policy.typedName('/home/alice'), isNull);
  });

  test('a known command goes out with "!", names itself and mentions its '
      'bot', () {
    final message = _policy.messageFor('/GIF a cat', [
      _command('gif {search...}'),
    ], maxLength: 1000);

    expect(message?.text, '!GIF a cat');
    expect(message?.content, {
      'org.matrix.msc4332.command': {
        'syntax': 'gif {search...}',
        'arguments': {
          'search...': ['a', 'cat'],
        },
      },
      'm.mentions': {
        'user_ids': [_bot],
      },
    });
  });

  test('the last argument takes the rest of the line', () {
    expect(
      _sentCommand('/remind  noon  call Bob', _command('remind {when} {what}')),
      {
        'syntax': 'remind {when} {what}',
        'arguments': {'when': 'noon', 'what': 'call Bob'},
      },
    );
  });

  test('an argument not typed is left out', () {
    expect(_sentCommand('/remind noon', _command('remind {when} {what...}')), {
      'syntax': 'remind {when} {what...}',
      'arguments': {'when': 'noon'},
    });
  });

  test('a literal word of the syntax is no argument', () {
    expect(_sentCommand('/task Add milk', _command('task add {title}')), {
      'syntax': 'task add {title}',
      'arguments': {'title': 'milk'},
    });
    expect(
      _sentCommand('/meet Bob at noon', _command('meet {who} at {time}')),
      {
        'syntax': 'meet {who} at {time}',
        'arguments': {'who': 'Bob', 'time': 'noon'},
      },
    );
    expect(
      _sentCommand('/note buy milk please', _command('note {text} please')),
      {
        'syntax': 'note {text} please',
        'arguments': {'text': 'buy milk'},
      },
    );
  });

  test('an argument name may hold spaces or be quoted', () {
    expect(
      _sentCommand('/lookup Alice Doe', _command('lookup {display name}')),
      {
        'syntax': 'lookup {display name}',
        'arguments': {'display name': 'Alice Doe'},
      },
    );
    expect(_sentCommand('/gif cat', _command('gif "{search}"')), {
      'syntax': 'gif "{search}"',
      'arguments': {'search': 'cat'},
    });
  });

  test('of commands with the same name, the one whose literal words are typed '
      'goes out', () {
    Object? sent(String text) => _policy.messageFor(text, [
      _command('task {title}'),
      _command('task add {title}'),
      _command('task done {id}'),
    ], maxLength: 1000)?.content['org.matrix.msc4332.command'];

    expect(sent('/task done 3'), {
      'syntax': 'task done {id}',
      'arguments': {'id': '3'},
    });
    expect(sent('/task add milk'), {
      'syntax': 'task add {title}',
      'arguments': {'title': 'milk'},
    });
    expect(sent('/task milk'), {
      'syntax': 'task {title}',
      'arguments': {'title': 'milk'},
    });
  });

  test('a command whose literal words are not typed is no bot command', () {
    final commands = [_command('task add {title}'), _command('task done {id}')];

    for (final text in ['/task', '/task remove milk']) {
      expect(_policy.messageFor(text, commands, maxLength: 1000), isNull);
    }
  });

  test(
    'words typed after a command without arguments are left in the text',
    () {
      final message = _policy.messageFor('/status please', [
        _command('status'),
      ], maxLength: 1000);

      expect(message?.text, '!status please');
      expect(message?.content, {
        'org.matrix.msc4332.command': {
          'syntax': 'status',
          'arguments': <String, Object>{},
        },
        'm.mentions': {
          'user_ids': [_bot],
        },
      });
    },
  );

  test('a syntax full of unclosed braces is read at once', () {
    final watch = Stopwatch()..start();

    _policy.messageFor('/status', [
      _command('status ${'{a ' * 20000}'),
    ], maxLength: 1000);

    expect(watch.elapsed, lessThan(const Duration(milliseconds: 500)));
  });

  test('an argument name may start with a brace', () {
    expect(_sentCommand('/gif cat', _command('gif {{search}}')), {
      'syntax': 'gif {{search}}',
      'arguments': {'{search': 'cat'},
    });
  });

  test('an unknown command is no bot command', () {
    expect(
      _policy.messageFor('/gift a cat', [
        _command('gif {search}'),
      ], maxLength: 1000),
      isNull,
    );
  });

  test('a command longer than one message goes out as typed and names '
      'nothing', () {
    final message = _policy.messageFor('/gif a cat', [
      _command('gif {search}'),
    ], maxLength: 9);

    expect(message?.text, '/gif a cat');
    expect(message?.content, isEmpty);
  });

  test('a command that fits one message exactly is still a command', () {
    expect(
      _sentCommand('/gif a cat', _command('gif {search}'), maxLength: 10),
      isNotNull,
    );
  });
}
