import 'package:freezed_annotation/freezed_annotation.dart';

part 'scheduled_message.freezed.dart';

@freezed
abstract class ScheduledMessage with _$ScheduledMessage {
  const factory ScheduledMessage({
    required String id,
    required String roomId,
    required String text,
    required DateTime sendAt,
    required Map<String, Object?> content,
  }) = _ScheduledMessage;
}
