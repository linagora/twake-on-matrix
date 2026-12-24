import 'package:twake_chat/domain/shared_chats/entities/shared_chat.dart';

abstract interface class SharedChatsSource {
  Stream<List<SharedChat>> watchRoomsWith(String userId);
}
