import 'package:freezed_annotation/freezed_annotation.dart';

part 'bot_command.freezed.dart';

@freezed
abstract class BotCommand with _$BotCommand {
  const factory BotCommand({
    required String botId,
    required String name,
    required String syntax,
    required String description,
  }) = _BotCommand;

  const BotCommand._();

  String get invocation => syntax
      .trim()
      .split(RegExp(r'\s+'))
      .takeWhile((word) => !word.contains('{'))
      .join(' ');
}
