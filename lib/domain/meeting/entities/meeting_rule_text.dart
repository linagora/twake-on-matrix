import 'package:twake_chat/domain/meeting/entities/meeting_rule.dart';

/// An RFC 5545 rule as the web client sends it: `FREQ=WEEKLY;BYDAY=MO,WE`.
class MeetingRuleText {
  const MeetingRuleText(this._text);

  final String _text;

  static const _maxLength = 1000;

  static const _frequencies = {
    'DAILY': MeetingFrequency.daily,
    'WEEKLY': MeetingFrequency.weekly,
    'MONTHLY': MeetingFrequency.monthly,
    'YEARLY': MeetingFrequency.yearly,
  };

  static const _keys = {
    'FREQ',
    'INTERVAL',
    'COUNT',
    'UNTIL',
    'WKST',
    'BYMONTH',
    'BYMONTHDAY',
    'BYSETPOS',
    'BYDAY',
  };

  /// Null when the rule is malformed or not supported.
  MeetingRule? get rule {
    if (_text.length > _maxLength) return null;
    try {
      final rule = _read(_parts);
      return _isCoherent(rule) ? rule : null;
    } on FormatException {
      return null;
    }
  }

  Map<String, _RuleValue> get _parts {
    final parts = <String, _RuleValue>{};
    for (final part in _text.split(';')) {
      final pair = part.split('=');
      if (pair.length != 2 || !_keys.contains(pair.first)) {
        throw FormatException('unknown part', part);
      }
      if (parts.containsKey(pair.first)) {
        throw FormatException('repeated part', part);
      }
      parts[pair.first] = _RuleValue(pair.last);
    }
    return parts;
  }

  static MeetingRule _read(Map<String, _RuleValue> parts) => MeetingRule(
    frequency:
        _frequencies[parts['FREQ']?.text] ??
        (throw const FormatException('FREQ')),
    interval: parts['INTERVAL']?.numberIn((min: 1, max: 99999)) ?? 1,
    weekStart: parts['WKST']?.weekday ?? 0,
    months: parts['BYMONTH']?.numbersIn((min: 1, max: 12)) ?? const [],
    monthDays: parts['BYMONTHDAY']?.numbersIn((min: -31, max: 31)) ?? const [],
    weekdays: parts['BYDAY']?.ordinalWeekdays ?? const [],
    positions: parts['BYSETPOS']?.numbersIn((min: -366, max: 366)) ?? const [],
    count: parts['COUNT']?.numberIn((min: 1, max: 999999)),
    until: parts['UNTIL']?.end,
  );

  static bool _isCoherent(MeetingRule rule) {
    final hasOrdinal = rule.weekdays.any((day) => day.ordinal != 0);
    return switch (rule.frequency) {
          MeetingFrequency.daily => !hasOrdinal,
          MeetingFrequency.weekly => !hasOrdinal && rule.monthDays.isEmpty,
          MeetingFrequency.monthly || MeetingFrequency.yearly => true,
        } &&
        (rule.count == null || rule.until == null);
  }
}

typedef _Range = ({int min, int max});

/// What follows the `=` of a part, or one item of its list.
class _RuleValue {
  const _RuleValue(this.text);

  final String text;

  static const _weekdays = ['MO', 'TU', 'WE', 'TH', 'FR', 'SA', 'SU'];

  static final _integer = RegExp(r'^[+-]?\d{1,6}$');
  static final _ordinalWeekday = RegExp(r'^([+-]?\d{1,2})?([A-Z]{2})$');
  static final _date = RegExp(
    r'^(\d{4})(\d\d)(\d\d)(?:T(\d\d)(\d\d)(\d\d)(Z)?)?$',
  );
  static final _separators = RegExp('[-:]');

  Iterable<_RuleValue> get _items => text.split(',').map(_RuleValue.new);

  /// No part of a rule accepts zero.
  int numberIn(_Range range) {
    final value = _integer.hasMatch(text) ? int.parse(text) : 0;
    if (value == 0 || value != value.clamp(range.min, range.max)) {
      throw FormatException('number', text);
    }
    return value;
  }

  List<int> numbersIn(_Range range) =>
      _items.map((item) => item.numberIn(range)).toList();

  int get weekday {
    final weekday = _weekdays.indexOf(text);
    return weekday < 0 ? throw FormatException('weekday', text) : weekday;
  }

  List<MeetingWeekday> get ordinalWeekdays =>
      _items.map((item) => item._weekdayWithOrdinal).toList();

  MeetingWeekday get _weekdayWithOrdinal {
    final match = _ordinalWeekday.firstMatch(text);
    if (match == null) throw FormatException('weekday', text);
    final ordinal = match[1];
    return (
      ordinal: ordinal == null
          ? 0
          : _RuleValue(ordinal).numberIn((min: -53, max: 53)),
      weekday: _RuleValue(match[2]!).weekday,
    );
  }

  MeetingRuleEnd get end {
    final match = _date.firstMatch(text);
    if (match == null) throw FormatException('UNTIL', text);
    int part(int group, {int orElse = 0}) =>
        int.parse(match[group] ?? '$orElse');
    final wallClock = DateTime.utc(
      part(1),
      part(2),
      part(3),
      part(4, orElse: 23),
      part(5, orElse: 59),
      part(6, orElse: 59),
    );
    final isUtc = match[7] != null;
    final written = isUtc ? text.substring(0, text.length - 1) : text;
    final read = wallClock.toIso8601String().replaceAll(_separators, '');
    if (!read.startsWith(written)) {
      throw FormatException('impossible date', text);
    }
    return MeetingRuleEnd(wallClock: wallClock, isUtc: isUtc);
  }
}
