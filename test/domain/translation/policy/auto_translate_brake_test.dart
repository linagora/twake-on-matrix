import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/domain/translation/policy/auto_translate_brake.dart';

class _Clock {
  _Clock(this.current);

  DateTime current;

  DateTime now() => current;

  void advance(Duration by) => current = current.add(by);
}

void main() {
  final t0 = DateTime(2026, 12, 1, 10);

  late _Clock clock;
  late AutoTranslateBrake brake;

  setUp(() {
    clock = _Clock(t0);
    brake = AutoTranslateBrake(now: clock.now);
  });

  test('admits a message once', () {
    expect(brake.admit('a'), isTrue);
    expect(brake.admit('a'), isFalse);
  });

  test('drops the 21st start of a minute', () {
    for (var i = 0; i < AutoTranslateBrake.perMinute; i++) {
      expect(brake.admit('id$i'), isTrue);
    }
    expect(brake.admit('id20'), isFalse);

    clock.advance(const Duration(seconds: 61));

    expect(brake.admit('fresh'), isTrue);
    expect(brake.admit('id20'), isFalse);
  });

  test('forgets the oldest id past 500', () {
    for (var i = 0; i <= AutoTranslateBrake.seenCap; i++) {
      brake.admit('id$i');
    }
    clock.advance(const Duration(seconds: 61));

    expect(brake.admit('id${AutoTranslateBrake.seenCap}'), isFalse);
    expect(brake.admit('id0'), isTrue);
  });

  test('a 429 pauses until the window ends', () {
    expect(brake.admit('a'), isTrue);
    clock.current = t0.add(const Duration(seconds: 10));
    expect(brake.admit('b'), isTrue);
    clock.current = t0.add(const Duration(seconds: 20));
    brake.pause();

    clock.current = t0.add(const Duration(seconds: 59));
    expect(brake.admit('late'), isFalse);

    clock.current = t0.add(const Duration(seconds: 60));
    expect(brake.admit('after'), isTrue);
    expect(brake.admit('late'), isFalse);
  });

  test('a 429 with no start in the window pauses for one window', () {
    brake.pause();

    clock.current = t0.add(const Duration(seconds: 59));
    expect(brake.admit('late'), isFalse);

    clock.current = t0.add(const Duration(seconds: 60));
    expect(brake.admit('after'), isTrue);
  });

  test('says it is paused until the window ends', () {
    var now = DateTime.utc(2026, 12, 1, 10);
    final brake = AutoTranslateBrake(now: () => now);

    expect(brake.isPaused, isFalse);
    brake.pause();
    expect(brake.isPaused, isTrue);

    now = now.add(AutoTranslateBrake.window);
    expect(brake.isPaused, isFalse);
  });
}
