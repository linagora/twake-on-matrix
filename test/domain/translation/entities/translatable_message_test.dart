import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/domain/translation/entities/translatable_message.dart';

void main() {
  TranslatableMessage messageWith({
    String text = 'Bonjour',
    bool isOwn = false,
    MessageTextKind kind = MessageTextKind.text,
  }) =>
      TranslatableMessage(eventId: r'$e', text: text, isOwn: isOwn, kind: kind);

  test("someone else's text is translatable", () {
    expect(messageWith().isTranslatable, isTrue);
    expect(messageWith(kind: MessageTextKind.emote).isTranslatable, isTrue);
  });

  test('own message is not translatable', () {
    expect(messageWith(isOwn: true).isTranslatable, isFalse);
  });

  test('other kinds are not translatable', () {
    expect(messageWith(kind: MessageTextKind.other).isTranslatable, isFalse);
  });

  test('blank text is not translatable', () {
    expect(messageWith(text: '  \n').isTranslatable, isFalse);
  });
}
