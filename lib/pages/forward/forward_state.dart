import 'package:freezed_annotation/freezed_annotation.dart';

part 'forward_state.freezed.dart';

@freezed
sealed class ForwardState with _$ForwardState {
  const factory ForwardState.idle() = ForwardIdle;

  const factory ForwardState.sending() = ForwardSending;

  const factory ForwardState.done({
    required int successCount,
    required int partialCount,
    required int totalCount,
    @Default(<String>[]) List<String> roomIds,
  }) = ForwardDone;
}
