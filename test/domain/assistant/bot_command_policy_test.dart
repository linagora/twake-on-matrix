import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/domain/assistant/entities/bot_command.dart';
import 'package:twake_chat/domain/assistant/policy/bot_command_policy.dart';

const _policy = BotCommandPolicy();

BotCommand _command(String syntax) =>
    BotCommand(name: syntax.split(' ').first, syntax: syntax, description: '');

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

  test('a known command goes out with "!" and names itself', () {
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

  test('a word of the syntax that is not an argument is ignored', () {
    expect(_sentCommand('/task add milk', _command('task add {title}')), {
      'syntax': 'task add {title}',
      'arguments': {'title': 'add milk'},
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
