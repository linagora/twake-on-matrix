import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:twake_chat/domain/profile/entities/avatar_upload.dart';

part 'group_info_changes.freezed.dart';

/// Null fields are left as they are on the server.
@freezed
abstract class GroupInfoChanges with _$GroupInfoChanges {
  const factory GroupInfoChanges({
    GroupAvatarChange? avatar,
    String? name,
    String? topic,
  }) = _GroupInfoChanges;
}

@freezed
sealed class GroupAvatarChange with _$GroupAvatarChange {
  const factory GroupAvatarChange.set(AvatarUpload upload) = SetGroupAvatar;

  const factory GroupAvatarChange.remove() = RemoveGroupAvatar;
}
