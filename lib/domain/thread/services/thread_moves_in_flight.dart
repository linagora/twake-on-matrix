import 'package:twake_chat/domain/thread/entities/movable_message.dart';

final class ThreadMovesInFlight {
  final Set<(String, String)> _moves = {};

  bool begin(MovableMessage message) => _moves.add(_keyOf(message));

  void end(MovableMessage message) => _moves.remove(_keyOf(message));

  (String, String) _keyOf(MovableMessage message) =>
      (message.roomId, message.eventId);
}
