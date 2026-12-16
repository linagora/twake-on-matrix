import 'package:twake_chat/domain/saved_messages_room/repositories/saved_messages_room_repository.dart';

class WatchSavedMessagesRoomUseCase {
  const WatchSavedMessagesRoomUseCase(this._repository);

  final SavedMessagesRoomRepository _repository;

  Stream<String?> execute() => _repository.watchRoomId();
}
