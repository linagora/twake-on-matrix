import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/saved_messages_room/repositories/saved_messages_room_repository.provider.dart';
import 'package:twake_chat/domain/saved_messages_room/usecases/watch_saved_messages_room_usecase.dart';

part 'watch_saved_messages_room_usecase.provider.g.dart';

@riverpod
WatchSavedMessagesRoomUseCase watchSavedMessagesRoomUseCase(Ref ref) =>
    WatchSavedMessagesRoomUseCase(
      ref.watch(savedMessagesRoomRepositoryProvider),
    );

@riverpod
Stream<String?> savedMessagesRoomId(Ref ref) =>
    ref.watch(watchSavedMessagesRoomUseCaseProvider).execute();
