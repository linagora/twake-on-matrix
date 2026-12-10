import 'dart:math';

final _random = Random.secure();

/// A random UUID v4: the id of a visit, never tied to a person.
String newVisitId() {
  final bytes = List<int>.generate(16, (_) => _random.nextInt(256));
  bytes[6] = (bytes[6] & 0x0f) | 0x40;
  bytes[8] = (bytes[8] & 0x3f) | 0x80;
  final hex = [for (final b in bytes) b.toRadixString(16).padLeft(2, '0')];
  return '${hex.sublist(0, 4).join()}-${hex.sublist(4, 6).join()}-'
      '${hex.sublist(6, 8).join()}-${hex.sublist(8, 10).join()}-'
      '${hex.sublist(10).join()}';
}

/// The ISO 8601 week of [date], `2026-W50`: its year is the one of the
/// Thursday of the week.
String isoWeekOf(DateTime date) {
  final day = DateTime.utc(date.year, date.month, date.day);
  final thursday = day.add(Duration(days: DateTime.thursday - day.weekday));
  final dayOfYear = thursday.difference(DateTime.utc(thursday.year)).inDays;
  final week = (dayOfYear ~/ 7 + 1).toString().padLeft(2, '0');
  return '${thursday.year}-W$week';
}
