extension MeetingUtcOffsetExtension on Duration {
  String get utcOffsetLabel {
    if (this == Duration.zero) return 'UTC';
    final sign = isNegative ? '-' : '+';
    final minutes = inMinutes.abs();
    final rest = minutes % 60;
    final suffix = rest == 0 ? '' : ':${rest.toString().padLeft(2, '0')}';
    return 'UTC$sign${minutes ~/ 60}$suffix';
  }
}

extension MeetingTimeZoneNameExtension on String {
  static final _abbreviation = RegExp(r'^[A-Z]{2,5}$');

  static const _offsetNames = {'UTC', 'GMT'};

  String? get timeZoneAbbreviation =>
      _abbreviation.hasMatch(this) && !_offsetNames.contains(this)
      ? this
      : null;
}

extension MeetingZoneSpanExtension on DateTime {
  List<DateTime> zonesUntil(DateTime end) =>
      timeZoneOffset == end.timeZoneOffset ? [this] : [this, end];
}
