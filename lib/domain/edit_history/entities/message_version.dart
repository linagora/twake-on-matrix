import 'package:freezed_annotation/freezed_annotation.dart';

part 'message_version.freezed.dart';

@freezed
abstract class MessageVersion with _$MessageVersion {
  const factory MessageVersion({
    required String body,
    required DateTime sentAt,
    required String senderId,
  }) = _MessageVersion;
}
