import 'package:twake_chat/domain/assistant/entities/bot_command.dart';

abstract interface class BotCommandSource {
  Future<Map<String, List<BotCommand>>> announcedIn(String roomId);

  Future<bool> hasJoined(String roomId, String userId);
}
