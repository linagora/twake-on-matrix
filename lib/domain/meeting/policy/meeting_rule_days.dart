import 'package:twake_chat/domain/meeting/entities/meeting_rule.dart';

/// The days a rule falls on, each as its midnight in a UTC [DateTime].
///
/// [_firstDay] always counts as the first occurrence (RFC 5545 3.8.5.3).
class MeetingRuleDays {
  MeetingRuleDays(MeetingRule rule, this._firstDay)
    : _rule = _withDefaults(rule, _firstDay);

  static const _oneDay = Duration(days: 1);

  final MeetingRule _rule;
  final DateTime _firstDay;

  /// Ascending, from the start of the period of [day].
  Iterable<DateTime> from(DateTime day, {required DateTime to}) sync* {
    for (var period = _periodAt(day); !_startOf(period).isAfter(to); period++) {
      yield* _daysOf(period);
    }
  }

  /// Descending, from the end of the period of [day].
  Iterable<DateTime> backFrom(DateTime day, {required DateTime to}) sync* {
    for (var period = _periodAt(day); period >= 0; period--) {
      if (!_endAfter(_startOf(period)).isAfter(to)) return;
      yield* _daysOf(period).reversed;
    }
  }

  static MeetingRule _withDefaults(MeetingRule rule, DateTime first) {
    if (rule.weekdays.isNotEmpty || rule.monthDays.isNotEmpty) return rule;
    return switch (rule.frequency) {
      MeetingFrequency.daily => rule,
      MeetingFrequency.weekly => rule.copyWith(
        weekdays: [(ordinal: 0, weekday: first.weekday - 1)],
      ),
      MeetingFrequency.monthly => rule.copyWith(monthDays: [first.day]),
      MeetingFrequency.yearly => rule.copyWith(
        monthDays: [first.day],
        months: rule.months.isEmpty ? [first.month] : rule.months,
      ),
    };
  }

  int _periodAt(DateTime day) {
    if (!day.isAfter(_firstDay)) return 0;
    final years = day.year - _firstDay.year;
    final units = switch (_rule.frequency) {
      MeetingFrequency.daily => day.difference(_firstDay).inDays,
      MeetingFrequency.weekly => day.difference(_startOf(0)).inDays ~/ 7,
      MeetingFrequency.monthly => years * 12 + day.month - _firstDay.month,
      MeetingFrequency.yearly => years,
    };
    return units ~/ _rule.interval;
  }

  DateTime _startOf(int period) {
    final DateTime(:year, :month, :day, :weekday) = _firstDay;
    final step = period * _rule.interval;
    final daysIntoWeek = (weekday - 1 - _rule.weekStart) % 7;
    return switch (_rule.frequency) {
      MeetingFrequency.daily => DateTime.utc(year, month, day + step),
      MeetingFrequency.weekly => DateTime.utc(
        year,
        month,
        day - daysIntoWeek + 7 * step,
      ),
      MeetingFrequency.monthly => DateTime.utc(year, month + step),
      MeetingFrequency.yearly => DateTime.utc(year + step),
    };
  }

  /// The day after the last one of the period that begins on [start].
  DateTime _endAfter(DateTime start) => switch (_rule.frequency) {
    MeetingFrequency.daily => start.add(_oneDay),
    MeetingFrequency.weekly => start.add(_oneDay * 7),
    MeetingFrequency.monthly => DateTime.utc(start.year, start.month + 1),
    MeetingFrequency.yearly => DateTime.utc(start.year + 1),
  };

  List<DateTime> _daysOf(int period) {
    final start = _startOf(period);
    final end = _endAfter(start);
    final matching = [
      for (var day = start; day.isBefore(end); day = day.add(_oneDay))
        if (_matches(day)) day,
    ];
    final days = _atPositions(
      matching,
    ).where((day) => !day.isBefore(_firstDay));
    final isFirstLeftOut = period == 0 && !days.contains(_firstDay);
    return [if (isFirstLeftOut) _firstDay, ...days];
  }

  List<DateTime> _atPositions(List<DateTime> days) {
    if (_rule.positions.isEmpty) return days;
    final indexes = {
      for (final position in _rule.positions)
        position > 0 ? position - 1 : days.length + position,
    };
    return [
      for (final (index, day) in days.indexed)
        if (indexes.contains(index)) day,
    ];
  }

  bool _matches(DateTime day) {
    final MeetingRule(:months, :weekdays) = _rule;
    if (months.isNotEmpty && !months.contains(day.month)) return false;
    return _isMonthDay(day) &&
        (weekdays.isEmpty || weekdays.any((item) => _isWeekday(item, day)));
  }

  bool _isMonthDay(DateTime day) {
    final monthDays = _rule.monthDays;
    return monthDays.isEmpty ||
        monthDays.contains(day.day) ||
        monthDays.contains(day.day - _monthLength(day) - 1);
  }

  bool _isWeekday(MeetingWeekday item, DateTime day) {
    if (item.weekday != day.weekday - 1) return false;
    if (item.ordinal == 0) return true;
    final isInYear =
        _rule.frequency == MeetingFrequency.yearly && _rule.months.isEmpty;
    final yearStart = DateTime.utc(day.year);
    final index = isInYear ? day.difference(yearStart).inDays + 1 : day.day;
    final length = isInYear
        ? DateTime.utc(day.year + 1).difference(yearStart).inDays
        : _monthLength(day);
    return item.ordinal > 0
        ? (index + 6) ~/ 7 == item.ordinal
        : (length - index + 7) ~/ 7 == -item.ordinal;
  }

  static int _monthLength(DateTime day) =>
      DateTime.utc(day.year, day.month + 1, 0).day;
}
