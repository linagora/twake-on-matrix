import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:twake_chat/domain/meeting/entities/meeting_rule.dart';
import 'package:twake_chat/domain/meeting/entities/meeting_rule_text.dart';

part 'meeting_recurrence.freezed.dart';

/// The dates are local to the zone of the meeting, as the web client sends
/// them: `yyyy-MM-ddTHH:mm:ss`, or `yyyy-MM-dd` for an all-day meeting.
@freezed
abstract class MeetingRecurrence with _$MeetingRecurrence {
  const factory MeetingRecurrence({
    required MeetingRule rule,
    required List<String> excludedDates,
    required List<MeetingOverride> overrides,
  }) = _MeetingRecurrence;

  /// Null when a part is malformed or the rule is not supported.
  static MeetingRecurrence? fromContent(Object? content) {
    if (content case {
      'rrule': final String text,
      'exdates': final List<Object?> excluded,
      'overrides': final List<Object?> changes,
    }) {
      final rule = MeetingRuleText(text).rule;
      final overrides = changes.map(MeetingOverride.fromContent).nonNulls;
      final areDatesRead =
          excluded.every(MeetingOverride.isDateText) &&
          overrides.length == changes.length;
      if (rule == null || !areDatesRead) return null;
      return MeetingRecurrence(
        rule: rule,
        excludedDates: excluded.cast<String>().toList(),
        overrides: overrides.toList(),
      );
    }
    return null;
  }
}

@freezed
abstract class MeetingOverride with _$MeetingOverride {
  const factory MeetingOverride({
    required String recurrenceId,
    required String start,
    required String end,
    required bool isCancelled,
  }) = _MeetingOverride;

  static const _maxDateLength = 32;

  static MeetingOverride? fromContent(Object? content) {
    if (content is! Map) return null;
    final recurrenceId = content['recurrence_id'];
    final start = content['start'];
    final end = content['end'];
    final isCancelled = content['cancelled'];
    if (![recurrenceId, start, end].every(isDateText) || isCancelled is! bool) {
      return null;
    }
    return MeetingOverride(
      recurrenceId: recurrenceId as String,
      start: start as String,
      end: end as String,
      isCancelled: isCancelled,
    );
  }

  static bool isDateText(Object? value) =>
      value is String && value.length <= _maxDateLength;
}
