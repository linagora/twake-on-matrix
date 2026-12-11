import 'package:twake_chat/data/saved_messages_room/datasources/saved_messages_room_datasource.dart';
import 'package:twake_chat/domain/saved_messages_room/repositories/saved_messages_room_repository.dart';

class SavedMessagesRoomRepositoryImpl implements SavedMessagesRoomRepository {
  const SavedMessagesRoomRepositoryImpl(this._datasource);

  final SavedMessagesRoomDatasource _datasource;

  @override
  Stream<String?> watchRoomId() => _datasource.watchRoomId();

  @override
  Future<String?> fetchRoomId() => _datasource.fetchRoomId();

  @override
  Future<bool> isUsable(String roomId) => _datasource.isUsable(roomId);

  @override
  Future<String?> findOldestRoom() => _datasource.findOldestRoom();

  @override
  Future<String> createRoom({required String name}) =>
      _datasource.createRoom(name: name);

  @override
  Future<void> saveRoomId(String roomId) => _datasource.saveRoomId(roomId);

  @override
  Future<void> discardRoom(String roomId) => _datasource.discardRoom(roomId);

  @override
  Future<void> leaveEmptyDuplicates(String keptRoomId) =>
      _datasource.leaveEmptyDuplicates(keptRoomId);
}
