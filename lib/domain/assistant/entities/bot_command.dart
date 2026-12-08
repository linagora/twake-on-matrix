import 'package:freezed_annotation/freezed_annotation.dart';

part 'bot_command.freezed.dart';

@freezed
abstract class BotCommand with _$BotCommand {
  const factory BotCommand({
    required String name,
    required String syntax,
    required String description,
  }) = _BotCommand;
}
