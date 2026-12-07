import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/domain/group_info/exceptions/group_info_exception.dart';
import 'package:twake_chat/domain/group_info/usecases/enable_group_encryption_usecase.provider.dart';
import 'package:twake_chat/domain/group_info/usecases/get_group_info_usecase.provider.dart';
import 'package:twake_chat/domain/group_info/usecases/save_group_info_usecase.provider.dart';
import 'package:twake_chat/domain/profile/entities/avatar_upload.dart';
import 'package:twake_chat/pages/chat_details/chat_details_edit_state.dart';

part 'chat_details_edit_controller.g.dart';

@riverpod
class ChatDetailsEditController extends _$ChatDetailsEditController {
  @override
  ChatDetailsEditState build(String roomId) {
    final info = ref.watch(getGroupInfoUseCaseProvider).execute(roomId);
    return ChatDetailsEditState(
      isEncrypted: info.isEncrypted,
      isSupportChat: info.isSupportChat,
    );
  }

  /// Throws [SaveGroupInfoException].
  Future<void> save({
    AvatarUpload? avatar,
    bool removeAvatar = false,
    String? name,
    String? topic,
  }) => ref
      .read(saveGroupInfoUseCaseProvider)
      .execute(
        roomId,
        avatar: avatar,
        removeAvatar: removeAvatar,
        name: name,
        topic: topic,
      );

  /// Throws [EnableGroupEncryptionException].
  Future<void> enableEncryption() async {
    await ref.read(enableGroupEncryptionUseCaseProvider).execute(roomId);
    if (!ref.mounted) return;
    state = state.copyWith(isEncrypted: true);
  }
}
