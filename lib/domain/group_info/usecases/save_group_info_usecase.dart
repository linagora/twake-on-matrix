import 'package:twake_chat/domain/group_info/entities/group_info_changes.dart';
import 'package:twake_chat/domain/group_info/exceptions/group_info_exception.dart';
import 'package:twake_chat/domain/group_info/repositories/group_info_repository.dart';

final class SaveGroupInfoUseCase {
  const SaveGroupInfoUseCase(this._repository);

  final GroupInfoRepository _repository;

  /// Throws [InvalidGroupNameException] for a blank name, else
  /// [SaveGroupInfoException].
  Future<void> execute(String roomId, GroupInfoChanges changes) async {
    final name = changes.name;
    if (name != null && name.trim().isEmpty) {
      throw InvalidGroupNameException(name);
    }
    try {
      await _applyAvatar(roomId, changes.avatar);
      if (name != null) await _repository.setName(roomId, name);
      final topic = changes.topic;
      if (topic != null) await _repository.setTopic(roomId, topic);
    } on Exception catch (e, s) {
      Error.throwWithStackTrace(SaveGroupInfoException(e), s);
    }
  }

  Future<void> _applyAvatar(String roomId, GroupAvatarChange? change) async {
    switch (change) {
      case null:
        return;
      case RemoveGroupAvatar():
        await _repository.setAvatar(roomId, null);
      case SetGroupAvatar(:final upload):
        await _repository.setAvatar(
          roomId,
          await _repository.uploadAvatar(upload),
        );
    }
  }
}
