import 'package:twake_chat/domain/meeting/entities/meeting.dart';
import 'package:twake_chat/domain/meeting/entities/meeting_recurrence.dart';
import 'package:twake_chat/domain/meeting/entities/meeting_rule.dart';
import 'package:twake_chat/domain/meeting/policy/meeting_rule_days.dart';
import 'package:twake_chat/domain/meeting/sources/time_zone_offsets_source.dart';

class MeetingOccurrencePolicy {
  const MeetingOccurrencePolicy(this._offsets);

  final TimeZoneOffsetsSource _offsets;

  /// The occurrence that is on or next at [now], or the last one when the
  /// series is over. [meeting] itself when there is none.
  Meeting shownAt(Meeting meeting, DateTime now) {
    final recurrence = meeting.recurrence;
    if (recurrence == null) return meeting;
    final series = _MeetingSeries(meeting, recurrence, _offsets);
    final shown = series.nextAt(now.toUtc()) ?? series.lastAt(now.toUtc());
    if (shown == null) return meeting;
    return meeting.copyWith(
      start: shown.start,
      end: shown.end,
      recurrence: null,
    );
  }
}

typedef _Window = ({DateTime start, DateTime end});

/// Dates and hours "on the wall" of the meeting are held in UTC [DateTime]s.
class _MeetingSeries {
  _MeetingSeries(this._meeting, this._recurrence, this._offsets) {
    final start = _meeting.start.toUtc();
    final wallClock = _meeting.isAllDay
        ? start
        : start.add(_offsets.offsetAt(_meeting.timeZone, start));
    _firstDay = _dayOf(wallClock);
    _timeOfDay = wallClock.difference(_firstDay);
    _days = MeetingRuleDays(_recurrence.rule, _firstDay);
  }

  /// How far the days of a rule are searched: 50 years, as the web client.
  static const _horizon = Duration(days: 50 * 366);

  static final _localDate = RegExp(
    r'^(\d{4})-(\d\d)-(\d\d)(?:T(\d\d):(\d\d):(\d\d))?$',
  );

  final Meeting _meeting;
  final MeetingRecurrence _recurrence;
  final TimeZoneOffsetsSource _offsets;
  late final DateTime _firstDay;
  late final Duration _timeOfDay;
  late final MeetingRuleDays _days;

  late final Duration _length = _meeting.end.difference(_meeting.start);

  late final DateTime? _until = _untilOf(_recurrence.rule.until);

  late final Set<String> _leftOut = {
    ..._recurrence.excludedDates,
    for (final change in _recurrence.overrides)
      if (change.isCancelled || _movedWindow(change) != null)
        change.recurrenceId,
  };

  late final List<_Window> _moved = [
    for (final change in _recurrence.overrides)
      if (!change.isCancelled) ?_movedWindow(change),
  ];

  _Window? nextAt(DateTime now) => [
    ?_nextGenerated(now),
    ..._moved.where((window) => window.end.isAfter(now)),
  ].fold(null, _earliest);

  /// Only right once [nextAt] finds nothing.
  _Window? lastAt(DateTime now) =>
      [?_lastGenerated(now), ..._moved].fold(null, _latest);

  _Window? _nextGenerated(DateTime now) {
    final firstLeft = _dayOf(
      now.subtract(_length),
    ).subtract(const Duration(days: 2));
    final until = _until;
    for (final day in _ascendingDays(firstLeft, now)) {
      if (day.isBefore(firstLeft)) continue;
      final window = _windowOn(day);
      if (until != null && window.start.isAfter(until)) return null;
      if (window.end.isAfter(now) && !_isLeftOut(day)) return window;
    }
    return null;
  }

  _Window? _lastGenerated(DateTime now) {
    if (_recurrence.rule.count != null) {
      final day = _ascendingDays(
        _firstDay,
        now,
      ).where((day) => !_isLeftOut(day)).lastOrNull;
      return day == null ? null : _windowOn(day);
    }
    final until = _until;
    final limit = until != null && until.isBefore(now) ? until : now;
    final limitDay = _dayOf(limit).add(const Duration(days: 1));
    final oldest = limitDay.subtract(_horizon);
    for (final day in _days.backFrom(limitDay, to: oldest)) {
      if (_isLeftOut(day)) continue;
      final window = _windowOn(day);
      if (!window.start.isAfter(limit)) return window;
    }
    return null;
  }

  /// A COUNT has to be counted from the first day; a series too old for that
  /// gives no day.
  Iterable<DateTime> _ascendingDays(DateTime firstLeft, DateTime now) {
    final today = _dayOf(now);
    final count = _recurrence.rule.count;
    final to = today.add(_horizon);
    if (count == null) return _days.from(firstLeft, to: to);
    if (_firstDay.isBefore(today.subtract(_horizon))) return const [];
    return _days.from(_firstDay, to: to).take(count);
  }

  /// The first occurrence keeps its own instant: its hour may be the second of
  /// two when the time changes.
  _Window _windowOn(DateTime day) {
    if (day == _firstDay) {
      return (start: _meeting.start.toUtc(), end: _meeting.end.toUtc());
    }
    final start = _instantOf(day.add(_timeOfDay));
    return (start: start, end: start.add(_length));
  }

  bool _isLeftOut(DateTime day) => _leftOut.contains(_keyOf(day));

  String _keyOf(DateTime day) {
    final text = day.add(_timeOfDay).toIso8601String();
    return text.substring(0, _meeting.isAllDay ? 10 : 19);
  }

  _Window? _movedWindow(MeetingOverride change) {
    final start = _instantOfText(change.start);
    final end = _instantOfText(change.end);
    if (start == null || end == null || start.isAfter(end)) return null;
    return (start: start, end: end);
  }

  DateTime? _instantOfText(String text) {
    final match = _localDate.firstMatch(text);
    final isDate = match?[4] == null;
    if (match == null || isDate != _meeting.isAllDay) return null;
    int part(int group) => int.parse(match[group] ?? '0');
    final wallClock = DateTime.utc(
      part(1),
      part(2),
      part(3),
      part(4),
      part(5),
      part(6),
    );
    final isPossible = wallClock.toIso8601String().startsWith(text);
    return isPossible ? _instantOf(wallClock) : null;
  }

  DateTime? _untilOf(MeetingRuleEnd? end) {
    if (end == null) return null;
    return end.isUtc ? end.wallClock : _instantOf(end.wallClock);
  }

  /// An hour that occurs twice is the first one; an hour that the change of
  /// time skips keeps the offset from before it (RFC 5545 3.3.5).
  DateTime _instantOf(DateTime wallClock) {
    if (_meeting.isAllDay) return wallClock;
    const day = Duration(days: 1);
    final zone = _meeting.timeZone;
    final before = _offsets.offsetAt(zone, wallClock.subtract(day));
    final after = _offsets.offsetAt(zone, wallClock.add(day));
    final instants = [
      for (final offset in {before, after})
        if (_offsets.offsetAt(zone, wallClock.subtract(offset)) == offset)
          wallClock.subtract(offset),
    ]..sort();
    return instants.isEmpty ? wallClock.subtract(before) : instants.first;
  }

  static _Window? _earliest(_Window? best, _Window window) =>
      best != null && !window.start.isBefore(best.start) ? best : window;

  static _Window? _latest(_Window? best, _Window window) =>
      best != null && !window.start.isAfter(best.start) ? best : window;

  static DateTime _dayOf(DateTime date) =>
      DateTime.utc(date.year, date.month, date.day);
}
