import 'package:freezed_annotation/freezed_annotation.dart';

part 'private_receipts_state.freezed.dart';

@freezed
abstract class PrivateReceiptsState with _$PrivateReceiptsState {
  const PrivateReceiptsState._();

  const factory PrivateReceiptsState({
    bool? enabled,
    @Default(false) bool saving,
  }) = _PrivateReceiptsState;

  bool get canChange => enabled != null && !saving;
}
