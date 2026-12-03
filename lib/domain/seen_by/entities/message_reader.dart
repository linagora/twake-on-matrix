import 'package:freezed_annotation/freezed_annotation.dart';

part 'message_reader.freezed.dart';

@freezed
abstract class MessageReader with _$MessageReader {
  const factory MessageReader({
    required String userId,
    required String displayName,
    Uri? avatarUri,
    required DateTime readAt,
  }) = _MessageReader;
}
