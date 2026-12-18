import 'package:freezed_annotation/freezed_annotation.dart';

part 'new_poll.freezed.dart';

@freezed
abstract class NewPoll with _$NewPoll {
  const factory NewPoll({
    required String question,
    required List<String> options,
    required int maxSelections,
  }) = _NewPoll;
}
