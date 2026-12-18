import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:twake_chat/domain/poll/entities/poll_option.dart';

part 'poll_start.freezed.dart';

@freezed
abstract class PollStart with _$PollStart {
  const factory PollStart({
    required String creatorId,
    required String question,
    required List<PollOption> options,
    required int maxSelections,
    required bool isDisclosed,
  }) = _PollStart;
}
