import 'package:freezed_annotation/freezed_annotation.dart';

part 'meeting_rule.freezed.dart';

enum MeetingFrequency { daily, weekly, monthly, yearly }

typedef MeetingWeekday = ({int ordinal, int weekday});

/// The part of an RFC 5545 rule that the web client supports.
@freezed
abstract class MeetingRule with _$MeetingRule {
  const factory MeetingRule({
    required MeetingFrequency frequency,
    required int interval,
    required int weekStart,
    required List<int> months,
    required List<int> monthDays,
    required List<MeetingWeekday> weekdays,
    required List<int> positions,
    int? count,
    MeetingRuleEnd? until,
  }) = _MeetingRule;
}

@freezed
abstract class MeetingRuleEnd with _$MeetingRuleEnd {
  const factory MeetingRuleEnd({
    /// The date and hour as written, held in a UTC [DateTime].
    required DateTime wallClock,
    required bool isUtc,
  }) = _MeetingRuleEnd;
}
