import 'package:freezed_annotation/freezed_annotation.dart';

part 'seen_by_message.freezed.dart';

@freezed
abstract class SeenByMessage with _$SeenByMessage {
  const factory SeenByMessage({
    required String roomId,
    required String eventId,
    required String senderId,
    String? threadRootId,
  }) = _SeenByMessage;
}
