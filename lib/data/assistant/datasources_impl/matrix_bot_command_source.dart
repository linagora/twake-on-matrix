import 'package:matrix/matrix.dart';
import 'package:twake_chat/domain/assistant/entities/bot_command.dart';
import 'package:twake_chat/domain/assistant/policy/bot_command_policy.dart';
import 'package:twake_chat/domain/assistant/sources/bot_command_source.dart';

class MatrixBotCommandSource implements BotCommandSource {
  const MatrixBotCommandSource(this._client);

  static const _stateTypes = ['org.matrix.msc4332.commands', 'm.bot.commands'];

  final Client _client;

  @override
  Future<Map<String, List<BotCommand>>> announcedIn(String roomId) async {
    final room = _client.getRoomById(roomId);
    if (room == null) return const {};
    try {
      await room.postLoad();
    } on Exception catch (error, stackTrace) {
      Logs().w('MatrixBotCommandSource: room not loaded', error, stackTrace);
    }
    final announced = <String, Map<String, BotCommand>>{};
    for (final type in _stateTypes) {
      for (final MapEntry(key: botId, value: state)
          in (room.states[type] ?? const {}).entries) {
        for (final command in _commandsOf(botId, state.content)) {
          (announced[botId] ??= {}).putIfAbsent(command.syntax, () => command);
        }
      }
    }
    return {
      for (final MapEntry(:key, :value) in announced.entries)
        key: value.values.toList(),
    };
  }

  @override
  Future<bool> hasJoined(String roomId, String userId) async {
    final room = _client.getRoomById(roomId);
    if (room == null || !userId.isValidMatrixIdStrict()) return false;
    final member =
        room.getState(EventTypes.RoomMember, userId)?.asUser(room) ??
        await room.requestUser(
          userId,
          ignoreErrors: true,
          requestProfile: false,
        );
    return member?.membership == Membership.join;
  }

  Iterable<BotCommand> _commandsOf(
    String botId,
    Map<String, Object?> content,
  ) sync* {
    const sigil = BotCommandPolicy.sigil;
    if ((content['sigil'] ?? sigil) != sigil) return;
    final entries = content['commands'];
    if (entries is! List) return;
    for (final Object? entry in entries) {
      if (entry case {'syntax': final String syntax}) {
        final name = syntax.trim().split(RegExp(r'\s+')).first;
        if (name.isEmpty || name.contains(RegExp('[/{]'))) continue;
        yield BotCommand(
          botId: botId,
          name: name,
          syntax: syntax,
          description: _descriptionOf(entry['description']),
        );
      }
    }
  }

  String _descriptionOf(Object? description) => switch (description) {
    {'m.text': [{'body': final String body}, ...]} => body,
    _ => '',
  };
}
