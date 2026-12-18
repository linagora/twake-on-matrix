import 'package:freezed_annotation/freezed_annotation.dart';

part 'poll_response.freezed.dart';

@freezed
abstract class PollResponse with _$PollResponse {
  const factory PollResponse({
    required String senderId,
    required List<String> optionIds,
    required DateTime sentAt,
  }) = _PollResponse;
}
