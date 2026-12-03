import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/seen_by/repositories/message_readers_repository.provider.dart';
import 'package:twake_chat/domain/seen_by/policy/message_readers_policy.dart';
import 'package:twake_chat/domain/seen_by/usecases/get_message_readers_usecase.dart';

part 'get_message_readers_usecase.provider.g.dart';

@riverpod
GetMessageReadersUseCase getMessageReadersUseCase(Ref ref) =>
    GetMessageReadersUseCase(
      ref.watch(messageReadersRepositoryProvider),
      const MessageReadersPolicy(),
    );
