import 'package:collection/collection.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/assistant/datasources_impl/matrix_bot_command_source.dart';
import 'package:twake_chat/domain/assistant/sources/bot_command_source.dart';
import 'package:twake_chat/providers/active_matrix_client_provider.dart';

part 'matrix_bot_command_source.provider.g.dart';

@riverpod
BotCommandSource? botCommandSource(Ref ref, String userId) {
  final client = ref.watch(
    accountClientsProvider.select(
      (clients) =>
          clients.firstWhereOrNull((client) => client.userID == userId),
    ),
  );
  return client == null ? null : MatrixBotCommandSource(client);
}
