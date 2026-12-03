import 'package:freezed_annotation/freezed_annotation.dart';

part 'poll_ref.freezed.dart';

@freezed
abstract class PollRef with _$PollRef {
  const factory PollRef({required String roomId, required String pollEventId}) =
      _PollRef;
}
