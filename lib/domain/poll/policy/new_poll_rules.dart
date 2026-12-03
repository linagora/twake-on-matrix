import 'package:characters/characters.dart';
import 'package:twake_chat/domain/poll/entities/new_poll.dart';

class NewPollRules {
  const NewPollRules();

  static const minOptions = 2;
  static const maxOptions = 20;
  static const maxTextLength = 150;

  NewPoll? read({
    required String question,
    required List<String> options,
    required bool allowsMultipleAnswers,
  }) {
    final trimmedQuestion = question.trim();
    final trimmedOptions = [
      for (final option in options)
        if (option.trim().isNotEmpty) option.trim(),
    ];
    final isValid =
        trimmedQuestion.isNotEmpty &&
        trimmedOptions.length >= minOptions &&
        trimmedOptions.length <= maxOptions &&
        [
          trimmedQuestion,
          ...trimmedOptions,
        ].every((text) => text.characters.length <= maxTextLength);
    if (!isValid) return null;
    return NewPoll(
      question: trimmedQuestion,
      options: trimmedOptions,
      maxSelections: allowsMultipleAnswers ? trimmedOptions.length : 1,
    );
  }
}
