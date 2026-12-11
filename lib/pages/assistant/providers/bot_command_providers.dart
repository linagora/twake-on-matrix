import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/assistant/datasources_impl/matrix_bot_command_source.provider.dart';
import 'package:twake_chat/domain/assistant/policy/bot_command_policy.dart';
import 'package:twake_chat/domain/assistant/usecases/load_bot_commands_usecase.dart';

part 'bot_command_providers.g.dart';

@riverpod
BotCommandPolicy botCommandPolicy(Ref ref) => const BotCommandPolicy();

@riverpod
LoadBotCommandsUseCase? loadBotCommandsUseCase(Ref ref, String userId) {
  final source = ref.watch(botCommandSourceProvider(userId));
  if (source == null) return null;
  return LoadBotCommandsUseCase(
    source: source,
    policy: ref.watch(botCommandPolicyProvider),
  );
}
