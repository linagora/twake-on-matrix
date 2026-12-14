import 'package:collection/collection.dart';
import 'package:twake_chat/domain/assistant/entities/bot_command.dart';

typedef BotCommandMessage = ({String text, Map<String, Object?> content});

typedef _CommandMatch = ({
  String syntax,
  int literalWords,
  Map<String, Object> arguments,
});

class BotCommandPolicy {
  const BotCommandPolicy();

  static const contentKey = 'org.matrix.msc4332.command';

  static final _typedCommand = RegExp(r'^/([^\s/]+)(?:\s|$)');
  static final _syntaxPart = RegExp(r'[^\s{]*\{([^}]+)\}[^\s{]*|\S+');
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
    final words = text.trim().split(_spaces).skip(1).toList();
    final match = maxBy(
      commands
          .where((command) => command.name.toLowerCase() == name)
          .map((command) => _match(command.syntax, words))
          .nonNulls,
      (match) => match.literalWords,
    );
    if (match == null) return null;
    if (text.length > maxLength) return (text: text, content: const {});
    return (
      text: '!${text.substring(1)}',
      content: {
        contentKey: {'syntax': match.syntax, 'arguments': match.arguments},
      },
    );
  }

  _CommandMatch? _match(String syntax, List<String> words) {
    final parts = _syntaxPart.allMatches(syntax).skip(1).toList();
    final lastArgument = parts.lastIndexWhere((part) => part[1] != null);
    final arguments = <String, Object>{};
    var position = 0;
    for (final (index, part) in parts.indexed) {
      final name = part[1];
      if (name == null) {
        final typed = words.elementAtOrNull(position++);
        if (typed?.toLowerCase() != part[0]!.toLowerCase()) return null;
        continue;
      }
      final isLast = index == lastArgument;
      final end = isLast
          ? words.length - (parts.length - 1 - index)
          : position + 1;
      if (position >= end || end > words.length) continue;
      final value = words.sublist(position, end);
      final key = name.replaceFirst(_variadic, '');
      if (isLast && name.endsWith('...')) {
        arguments['$key...'] = value;
      } else {
        arguments[key] = value.join(' ');
      }
      position = end;
    }
    return (
      syntax: syntax,
      literalWords: parts.where((part) => part[1] == null).length,
      arguments: arguments,
    );
  }
}
