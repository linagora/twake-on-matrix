import 'package:freezed_annotation/freezed_annotation.dart';

part 'poll_option_result.freezed.dart';

@freezed
abstract class PollOptionResult with _$PollOptionResult {
  const factory PollOptionResult({
    required String id,
    required String text,
    required int votes,
  }) = _PollOptionResult;
}
