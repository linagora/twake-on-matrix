import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/saved_messages/repositories/saved_messages_repository.provider.dart';
import 'package:twake_chat/domain/saved_messages/usecases/set_message_saved_usecase.dart';

part 'set_message_saved_usecase.provider.g.dart';

@riverpod
SetMessageSavedUseCase setMessageSavedUseCase(Ref ref) =>
    SetMessageSavedUseCase(
      ref.watch(savedMessagesRepositoryProvider),
      now: DateTime.now,
    );
