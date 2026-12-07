import 'package:twake_chat/domain/group_info/exceptions/group_info_exception.dart';
import 'package:twake_chat/domain/group_info/repositories/group_info_repository.dart';
import 'package:twake_chat/domain/profile/entities/avatar_upload.dart';

final class SaveGroupInfoUseCase {
  const SaveGroupInfoUseCase(this._repository);

  final GroupInfoRepository _repository;

  /// Saves only what is given; [removeAvatar] wins over [avatar]. Throws
  /// [InvalidGroupNameException] for a blank [name], else
  /// [SaveGroupInfoException].
  Future<void> execute(
    String roomId, {
    AvatarUpload? avatar,
    bool removeAvatar = false,
    String? name,
    String? topic,
  }) async {
    if (name != null && name.trim().isEmpty) {
      throw InvalidGroupNameException(name);
    }
    try {
      if (removeAvatar) {
        await _repository.setAvatar(roomId, null);
      } else if (avatar != null) {
        await _repository.setAvatar(
          roomId,
          await _repository.uploadAvatar(avatar),
        );
      }
      if (name != null) await _repository.setName(roomId, name);
      if (topic != null) await _repository.setTopic(roomId, topic);
    } on Exception catch (e, s) {
      Error.throwWithStackTrace(SaveGroupInfoException(e), s);
    }
  }
}
