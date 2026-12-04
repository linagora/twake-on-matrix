import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:twake_chat/domain/exception/call/call_exception.dart';

part 'mini_call_state.freezed.dart';

@freezed
sealed class MiniCallState with _$MiniCallState {
  const factory MiniCallState.hidden() = MiniCallHidden;

  const factory MiniCallState.shown({
    required String roomId,
    required String title,
    required int peopleCount,
  }) = MiniCallShown;

  const factory MiniCallState.failed({required CallException error}) =
      MiniCallFailed;
}
