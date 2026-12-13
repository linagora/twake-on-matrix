import 'package:collection/collection.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/assistant/datasources_impl/matrix_assistant_answer_source.dart';
import 'package:twake_chat/domain/assistant/sources/assistant_answer_source.dart';
import 'package:twake_chat/providers/active_matrix_client_provider.dart';

part 'matrix_assistant_answer_source.provider.g.dart';

@riverpod
AssistantAnswerSource assistantAnswerSource(Ref ref, String userId) =>
    MatrixAssistantAnswerSource(
      ref.watch(
        accountClientsProvider.select(
          (clients) =>
              clients.firstWhereOrNull((client) => client.userID == userId),
        ),
      ),
    );
