import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/domain/assistant/entities/bot_command.dart';
import 'package:twake_chat/domain/assistant/exceptions/assistant_exception.dart';
import 'package:twake_chat/domain/assistant/policy/bot_command_policy.dart';
import 'package:twake_chat/domain/assistant/sources/bot_command_source.dart';
import 'package:twake_chat/domain/assistant/usecases/load_bot_commands_usecase.dart';

const _me = '@alice:example.com';
const _named = '@bot_alice:example.com';
const _mine = '@helper:example.com';
const _other = '@bot_bob:example.com';

BotCommand _command(String name) =>
    BotCommand(botId: _mine, name: name, syntax: name, description: '');

class _Source implements BotCommandSource {
  _Source(this.announced, {Set<String>? joined})
    : joined = joined ?? announced.keys.toSet();

  final Map<String, List<BotCommand>> announced;
  final Set<String> joined;

  @override
  Future<Map<String, List<BotCommand>>> announcedIn(String roomId) async =>
      announced;

  @override
  Future<bool> hasJoined(String roomId, String userId) async =>
      joined.contains(userId);
}

void main() {
  var lookups = 0;

  setUp(() => lookups = 0);

  Future<List<String>> load(
    _Source source, {
    Future<String?> Function()? assistant,
    Set<String> reserved = const {},
    Duration? lookupTimeout,
  }) async {
    final commands =
        await LoadBotCommandsUseCase(
          source: source,
          policy: const BotCommandPolicy(),
        ).execute(
          roomId: '!room:example.com',
          userId: _me,
          reservedNames: reserved,
          lookupTimeout: lookupTimeout,
          assistantId: () {
            lookups++;
            return assistant?.call() ?? Future.value(_mine);
          },
        );
    return [for (final command in commands) command.name];
  }

  test('offers the commands of my assistant only', () async {
    final source = _Source({
      _mine: [_command('status')],
      _other: [_command('theirs')],
      _named: [_command('named')],
    });

    expect(await load(source), ['status']);
  });

  test(
    'without an assistant, offers those of the bot named after me',
    () async {
      final source = _Source({
        _named: [_command('named')],
        _other: [_command('theirs')],
      });

      expect(await load(source, assistant: () async => null), ['named']);
    },
  );

  test('when the assistant cannot be looked up, offers those of the bot named '
      'after me', () async {
    final source = _Source({
      _named: [_command('named')],
    });

    expect(
      await load(
        source,
        assistant: () async => throw const AssistantUnavailable(),
      ),
      ['named'],
    );
  });

  test('when the lookup takes too long, offers those of the bot named after '
      'me', () async {
    final source = _Source({
      _mine: [_command('status')],
      _named: [_command('named')],
    });

    expect(
      await load(
        source,
        assistant: () => Completer<String?>().future,
        lookupTimeout: const Duration(milliseconds: 1),
      ),
      ['named'],
    );
  });

  test('offers nothing while my assistant is not in the room', () async {
    final source = _Source({
      _mine: [_command('status')],
    }, joined: {});

    expect(await load(source), isEmpty);
  });

  test('a bot command never replaces a built-in one', () async {
    final source = _Source({
      _mine: [_command('Me'), _command('status')],
    });

    expect(await load(source, reserved: {'me'}), ['status']);
  });

  test('looks no assistant up in a room that announces no command', () async {
    expect(await load(_Source({})), isEmpty);
    expect(lookups, 0);
  });
}
