import 'package:twake_chat/domain/assistant/entities/bot_command.dart';
import 'package:twake_chat/domain/assistant/exceptions/assistant_exception.dart';
import 'package:twake_chat/domain/assistant/policy/bot_command_policy.dart';
import 'package:twake_chat/domain/assistant/sources/bot_command_source.dart';

class LoadBotCommandsUseCase {
  const LoadBotCommandsUseCase({
    required BotCommandSource source,
    required BotCommandPolicy policy,
  }) : _source = source,
       _policy = policy;

  final BotCommandSource _source;
  final BotCommandPolicy _policy;

  Future<List<BotCommand>> execute({
    required String roomId,
    required String userId,
    required Set<String> reservedNames,
    required Future<String?> Function() assistantId,
    Duration? lookupTimeout,
  }) async {
    final announced = await _source.announcedIn(roomId);
    if (announced.isEmpty) return const [];
    final botId =
        await _lookUp(assistantId, lookupTimeout) ??
        _policy.assistantIdNamedAfter(userId);
    final commands = announced[botId];
    if (commands == null || !await _source.hasJoined(roomId, botId)) {
      return const [];
    }
    return [
      for (final command in commands)
        if (!reservedNames.contains(command.name.toLowerCase())) command,
    ];
  }

  Future<String?> _lookUp(
    Future<String?> Function() assistantId,
    Duration? timeout,
  ) async {
    try {
      final lookup = assistantId();
      return await (timeout == null
          ? lookup
          : lookup.timeout(timeout, onTimeout: () => null));
    } on AssistantException {
      return null;
    }
  }
}
