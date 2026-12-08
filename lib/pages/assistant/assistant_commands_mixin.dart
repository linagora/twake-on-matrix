import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:twake_chat/data/assistant/datasources_impl/assistant_source.provider.dart';
import 'package:twake_chat/domain/assistant/entities/bot_command.dart';
import 'package:twake_chat/pages/assistant/providers/bot_command_providers.dart';

mixin AssistantCommandsMixin<T extends ConsumerStatefulWidget>
    on ConsumerState<T> {
  final _assistantLookups = <String, ProviderSubscription<Future<String?>>>{};

  Future<List<BotCommand>> loadAssistantCommands({
    required String userId,
    required String roomId,
    required Set<String> reservedNames,
  }) async {
    final useCase = ref.read(loadBotCommandsUseCaseProvider(userId));
    if (useCase == null) return const [];
    return useCase.execute(
      roomId: roomId,
      userId: userId,
      reservedNames: reservedNames,
      assistantId: () => _assistantIdOf(userId),
    );
  }

  Future<String?> _assistantIdOf(String userId) async {
    if (!mounted) return null;
    return (_assistantLookups[userId] ??= ref.listenManual(
      myAssistantUserIdProvider(userId).future,
      (_, _) {},
    )).read();
  }
}
