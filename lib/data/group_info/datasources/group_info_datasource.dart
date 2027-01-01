import 'package:twake_chat/domain/group_info/entities/room_encryption.dart';
import 'package:twake_chat/domain/profile/entities/avatar_upload.dart';

abstract class GroupInfoDatasource {
  Future<Uri> uploadAvatar(AvatarUpload avatar);

  Future<void> setAvatar(String roomId, Uri? avatarUrl);

  Future<void> setName(String roomId, String name);

  Future<void> setTopic(String roomId, String topic);

  Future<void> enableEncryption(String roomId);

  bool isEncrypted(String roomId);

  Stream<RoomEncryption> watchEncryption(String roomId);

  String? supportChatRoomId();
}
