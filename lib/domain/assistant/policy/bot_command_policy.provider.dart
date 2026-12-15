import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/domain/assistant/policy/bot_command_policy.dart';

part 'bot_command_policy.provider.g.dart';

@riverpod
BotCommandPolicy botCommandPolicy(Ref ref) => const BotCommandPolicy();
