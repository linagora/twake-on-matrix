import 'package:freezed_annotation/freezed_annotation.dart';

part 'shared_chat.freezed.dart';

@freezed
abstract class SharedChat with _$SharedChat {
  const factory SharedChat({
    required String roomId,
    required String name,
    required bool isNamed,
    Uri? avatar,
    required String personName,
    required int memberCount,
    required bool hasMessage,
    required DateTime lastActivity,
  }) = _SharedChat;
}
