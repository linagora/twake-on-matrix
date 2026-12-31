import 'dart:convert';

import 'package:characters/characters.dart';
import 'package:twake_chat/domain/tasks/entities/task_draft.dart';

class TaskDraftPolicy {
  const TaskDraftPolicy();

  static const maxTitleLength = 500;
  static const maxPrefilledTitleLength = 100;
  static const maxDescriptionLength = 50000;

  static final _spaces = RegExp(r'\s+');
  static final _punctuation = RegExp(r'[!-/:-@\[-`{-~]');

  TaskDraft fromMessage({
    required String text,
    required String author,
    required String roomName,
    required String link,
  }) {
    final source = '${_plain(author)} · ${_plain(roomName)}\n\n<$link>';
    final lines = const LineSplitter().convert(text.trim());
    if (lines.isEmpty) return TaskDraft(description: source);
    final quote = lines.map((line) => '> $line').join('\n');
    final room = maxDescriptionLength - source.length - 2;
    return TaskDraft(
      title: _fit(lines.first.trimRight(), maxPrefilledTitleLength),
      description: '${_fit(quote, room)}\n\n$source',
    );
  }

  String _plain(String name) => name
      .replaceAll(_spaces, ' ')
      .trim()
      .replaceAllMapped(_punctuation, (match) => '\\${match[0]}');

  String _fit(String text, int maxLength) {
    if (text.length <= maxLength) return text;
    var end = 0;
    for (final character in text.characters) {
      if (end + character.length > maxLength - 1) break;
      end += character.length;
    }
    return '${text.substring(0, end).trimRight()}…';
  }
}
