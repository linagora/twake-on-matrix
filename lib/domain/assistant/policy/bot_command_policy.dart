import 'package:twake_chat/domain/assistant/entities/bot_command.dart';

typedef BotCommandMessage = ({String text, Map<String, Object?> content});

class BotCommandPolicy {
  const BotCommandPolicy();

  static const contentKey = 'org.matrix.msc4332.command';

  static final _typedCommand = RegExp(r'^/([^\s/]+)(?:\s|$)');
  static final _argument = RegExp(r'^\{(.+)\}$');
  static final _variadic = RegExp(r'\.\.\.$');
  static final _spaces = RegExp(r'\s+');

  String assistantIdNamedAfter(String userId) =>
      userId.replaceFirst('@', '@bot_');

  String? typedName(String text) =>
      _typedCommand.firstMatch(text)?.group(1)?.toLowerCase();

  BotCommandMessage? messageFor(
    String text,
    Iterable<BotCommand> commands, {
    required int maxLength,
  }) {
    final name = typedName(text);
    for (final command in commands) {
      if (command.name.toLowerCase() != name) continue;
      if (text.length > maxLength) return (text: text, content: const {});
      return (
        text: '!${text.substring(1)}',
        content: {
          contentKey: {
            'syntax': command.syntax,
            'arguments': _argumentsOf(command, text),
          },
        },
      );
    }
    return null;
  }

  Map<String, Object> _argumentsOf(BotCommand command, String text) {
    final names = [
      for (final word in command.syntax.trim().split(_spaces).skip(1))
        ?_argument.firstMatch(word)?.group(1),
    ];
    final words = text
        .split(_spaces)
        .skip(1)
        .where((word) => word.isNotEmpty)
        .toList();
    final arguments = <String, Object>{};
    for (final (index, name) in names.indexed) {
      if (index >= words.length) break;
      final isLast = index == names.length - 1;
      final value = isLast ? words.sublist(index) : [words[index]];
      final key = name.replaceFirst(_variadic, '');
      if (isLast && name.endsWith('...')) {
        arguments['$key...'] = value;
      } else {
        arguments[key] = value.join(' ');
      }
    }
    return arguments;
  }
}
