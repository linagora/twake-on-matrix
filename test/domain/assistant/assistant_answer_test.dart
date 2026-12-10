import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/domain/assistant/entities/assistant_answer.dart';

void main() {
  test('answers oui and non in French', () {
    expect(AssistantAnswer.yes.wordFor('fr'), 'oui');
    expect(AssistantAnswer.no.wordFor('fr'), 'non');
  });

  test('answers yes and no in any other language', () {
    for (final language in ['en', 'vi', 'de', 'ru']) {
      expect(AssistantAnswer.yes.wordFor(language), 'yes');
      expect(AssistantAnswer.no.wordFor(language), 'no');
    }
  });
}
