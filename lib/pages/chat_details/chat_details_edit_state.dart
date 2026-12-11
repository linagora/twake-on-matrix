import 'package:freezed_annotation/freezed_annotation.dart';

part 'chat_details_edit_state.freezed.dart';

@freezed
abstract class ChatDetailsEditState with _$ChatDetailsEditState {
  const factory ChatDetailsEditState({
    required bool isEncrypted,
    required bool isSupportChat,
  }) = _ChatDetailsEditState;
}
