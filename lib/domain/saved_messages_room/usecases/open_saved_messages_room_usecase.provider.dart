import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/saved_messages_room/repositories/saved_messages_room_repository.provider.dart';
import 'package:twake_chat/domain/saved_messages_room/usecases/open_saved_messages_room_usecase.dart';

part 'open_saved_messages_room_usecase.provider.g.dart';

@riverpod
OpenSavedMessagesRoomUseCase openSavedMessagesRoomUseCase(Ref ref) =>
    OpenSavedMessagesRoomUseCase(
      ref.watch(savedMessagesRoomRepositoryProvider),
    );
