import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/data/meeting/datasources_impl/time_zone_offsets_source_impl.dart';

void main() {
  final source = TimeZoneOffsetsSourceImpl();

  for (final (zone, month, minutes) in const [
    ('Europe/Paris', 1, 60),
    ('Europe/Paris', 7, 120),
    ('America/New_York', 7, -240),
    ('Asia/Calcutta', 1, 330),
    ('Asia/Saigon', 1, 420),
    ('UTC', 7, 0),
    ('', 7, 0),
    ('Mars/Base', 7, 0),
  ]) {
    test('gives $minutes minutes to "$zone" in month $month', () {
      expect(
        source.offsetAt(zone, DateTime.utc(2026, month)),
        Duration(minutes: minutes),
      );
    });
  }
}
