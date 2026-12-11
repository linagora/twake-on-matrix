import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/presentation/extensions/meeting/meeting_time_zone_extension.dart';

void main() {
  group('utcOffsetLabel', () {
    for (final (offset, label) in const [
      (Duration.zero, 'UTC'),
      (Duration(hours: 1), 'UTC+1'),
      (Duration(hours: 14), 'UTC+14'),
      (Duration(hours: -3), 'UTC-3'),
      (Duration(hours: 5, minutes: 30), 'UTC+5:30'),
      (Duration(hours: -9, minutes: -30), 'UTC-9:30'),
      (Duration(hours: 5, minutes: 45), 'UTC+5:45'),
    ]) {
      test('reads $offset as $label', () {
        expect(offset.utcOffsetLabel, label);
      });
    }
  });

  group('timeZoneAbbreviation', () {
    for (final (name, abbreviation) in const [
      ('CET', 'CET'),
      ('PDT', 'PDT'),
      ('AEST', 'AEST'),
      ('UTC', null),
      ('GMT', null),
      ('+07', null),
      ('-0330', null),
      ('GMT+01:00', null),
      ('Central European Standard Time', null),
      ('', null),
    ]) {
      test('keeps "$name" as $abbreviation', () {
        expect(name.timeZoneAbbreviation, abbreviation);
      });
    }
  });

  group('zonesUntil', () {
    final summer = _ZonedTime(const Duration(hours: 2));
    final winter = _ZonedTime(const Duration(hours: 1));

    test('names one zone when both ends share the offset', () {
      expect(summer.zonesUntil(_ZonedTime(const Duration(hours: 2))), [summer]);
    });

    test('names each end when the offset changes between them', () {
      expect(summer.zonesUntil(winter), [summer, winter]);
    });
  });
}

class _ZonedTime extends Fake implements DateTime {
  @override
  final Duration timeZoneOffset;

  _ZonedTime(this.timeZoneOffset);
}
