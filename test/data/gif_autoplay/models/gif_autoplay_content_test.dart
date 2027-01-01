import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/data/gif_autoplay/models/gif_autoplay_content.dart';

void main() {
  const content = GifAutoplayContent();

  test('type_isTheOneOfTheWeb', () {
    expect(GifAutoplayContent.type, 'app.twake.chat.autoplay');
  });

  for (final enabled in [true, false]) {
    test('read_${enabled}_isTheSavedChoice', () {
      expect(content.read({'enabled': enabled}), enabled);
    });

    test('write_${enabled}_givesTheWebShape', () {
      expect(content.write(enabled: enabled), {'enabled': enabled});
    });
  }

  for (final malformed in <Object?>[
    null,
    'x',
    <String, Object?>{},
    {'enabled': null},
    {'enabled': 'false'},
    {'enabled': 0},
  ]) {
    test('read_${malformed}_isNoChoice', () {
      expect(content.read(malformed), isNull);
    });
  }
}
