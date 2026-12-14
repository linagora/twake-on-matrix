import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:twake_chat/pages/assistant/providers/my_assistant_user_id_provider.dart';
import 'package:twake_chat/domain/assistant/entities/bot_command.dart';
import 'package:twake_chat/domain/assistant/exceptions/assistant_exception.dart';
import 'package:twake_chat/domain/assistant/usecases/load_bot_commands_usecase.provider.dart';

mixin AssistantCommandsMixin<T extends ConsumerStatefulWidget>
    on ConsumerState<T> {
  final _assistantLookups = <String, ProviderSubscription<Future<String?>>>{};

  Future<List<BotCommand>> loadAssistantCommands({
    required String userId,
    required String roomId,
    required Set<String> reservedNames,
    Duration? lookupTimeout,
  }) async {
    final useCase = ref.read(loadBotCommandsUseCaseProvider(userId));
    if (useCase == null) return const [];
    return useCase.execute(
      roomId: roomId,
      userId: userId,
      reservedNames: reservedNames,
      lookupTimeout: lookupTimeout,
      assistantId: () => _assistantIdOf(userId),
    );
  }

  Future<String?> _assistantIdOf(String userId) async {
    if (!mounted) return null;
    final lookup = _assistantLookups[userId] ??= ref.listenManual(
      myAssistantUserIdProvider(userId).future,
      (_, _) {},
    );
    try {
      return await lookup.read();
    } on AssistantException {
      if (mounted) _assistantLookups.remove(userId)?.close();
      rethrow;
    }
  }
}
