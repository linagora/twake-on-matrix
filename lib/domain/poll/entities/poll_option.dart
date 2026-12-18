import 'package:freezed_annotation/freezed_annotation.dart';

part 'poll_option.freezed.dart';

@freezed
abstract class PollOption with _$PollOption {
  const factory PollOption({required String id, required String text}) =
      _PollOption;
}
