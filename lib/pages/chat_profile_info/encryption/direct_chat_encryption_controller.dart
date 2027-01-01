import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/domain/group_info/entities/room_encryption.dart';
import 'package:twake_chat/domain/group_info/usecases/enable_direct_chat_encryption_usecase.provider.dart';
import 'package:twake_chat/domain/group_info/usecases/watch_room_encryption_usecase.provider.dart';

part 'direct_chat_encryption_controller.g.dart';

@riverpod
class DirectChatEncryptionController extends _$DirectChatEncryptionController {
  @override
  Stream<RoomEncryption> build(String roomId) =>
      ref.watch(watchRoomEncryptionUseCaseProvider).execute(roomId);

  Future<void> enable() =>
      ref.read(enableDirectChatEncryptionUseCaseProvider).execute(roomId);
}
