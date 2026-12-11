import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/domain/forward/policy/forward_mark.dart';

void main() {
  const mark = ForwardMark();
  const text = {'msgtype': 'm.text', 'body': 'hello'};

  test('the copy carries an empty mark', () {
    expect(mark.addTo(text), {
      ...text,
      'app.twake.chat.forwarded': <String, Object?>{},
    });
    expect(text, isNot(contains('app.twake.chat.forwarded')));
  });

  for (final key in const [
    'app.twake.chat.forwarded',
    'm.forwarded',
    'com.famedly.app.forwarded',
  ]) {
    for (final Object? value in [<String, Object?>{}, 'junk', null]) {
      test('$key holding $value is read as a forward', () {
        expect(mark.isOn({...text, key: value}), isTrue);
      });
    }

    test('removing the mark drops $key', () {
      expect(mark.removeFrom({...text, key: <String, Object?>{}}), text);
    });
  }

  test('a message without a mark is not a forward', () {
    expect(mark.isOn(text), isFalse);
  });
}
