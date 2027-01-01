import 'package:twake_chat/data/group_info/datasources/group_info_datasource.dart';
import 'package:twake_chat/domain/group_info/entities/room_encryption.dart';
import 'package:twake_chat/domain/group_info/repositories/group_info_repository.dart';
import 'package:twake_chat/domain/profile/entities/avatar_upload.dart';

final class GroupInfoRepositoryImpl implements GroupInfoRepository {
  const GroupInfoRepositoryImpl(this._datasource);

  final GroupInfoDatasource _datasource;

  @override
  Future<Uri> uploadAvatar(AvatarUpload avatar) =>
      _datasource.uploadAvatar(avatar);

  @override
  Future<void> setAvatar(String roomId, Uri? avatarUrl) =>
      _datasource.setAvatar(roomId, avatarUrl);

  @override
  Future<void> setName(String roomId, String name) =>
      _datasource.setName(roomId, name);

  @override
  Future<void> setTopic(String roomId, String topic) =>
      _datasource.setTopic(roomId, topic);

  @override
  Future<void> enableEncryption(String roomId) =>
      _datasource.enableEncryption(roomId);

  @override
  bool isEncrypted(String roomId) => _datasource.isEncrypted(roomId);

  @override
  Stream<RoomEncryption> watchEncryption(String roomId) =>
      _datasource.watchEncryption(roomId);

  @override
  String? supportChatRoomId() => _datasource.supportChatRoomId();
}
