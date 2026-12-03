import 'package:freezed_annotation/freezed_annotation.dart';

part 'unread_mention_jump_state.freezed.dart';

@freezed
abstract class UnreadMentionJumpState with _$UnreadMentionJumpState {
  const factory UnreadMentionJumpState({String? lastJumpedEventId}) =
      _UnreadMentionJumpState;
}
