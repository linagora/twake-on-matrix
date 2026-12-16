import 'package:flutter/material.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';

class ScheduleMessagePicker {
  const ScheduleMessagePicker({DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  final DateTime Function() _clock;

  static const _firstSuggestion = Duration(minutes: 15);
  static const _shortestLead = Duration(minutes: 1);

  Future<DateTime?> pick(BuildContext context, {DateTime? current}) async {
    final l10n = L10n.of(context)!;
    final now = _clock();
    final today = DateTime(now.year, now.month, now.day);
    final earliest = now.add(_shortestLead);
    final latest = _oneYearAfter(today);
    final suggestion =
        current != null &&
            !current.isBefore(earliest) &&
            !current.isAfter(_oneYearAfter(now))
        ? current.toLocal()
        : now.add(_firstSuggestion);
    final day = await showDatePicker(
      context: context,
      initialDate: DateTime(suggestion.year, suggestion.month, suggestion.day),
      firstDate: DateTime(earliest.year, earliest.month, earliest.day),
      lastDate: latest,
      errorInvalidText: l10n.scheduleErrorDateOutOfRange,
    );
    if (day == null) return null;
    var initialTime = TimeOfDay.fromDateTime(suggestion);
    String? helpText;
    while (context.mounted) {
      final time = await showTimePicker(
        context: context,
        initialTime: initialTime,
        helpText: helpText,
      );
      if (time == null) return null;
      final chosen = DateTime(
        day.year,
        day.month,
        day.day,
        time.hour,
        time.minute,
      );
      final current = _clock();
      if (chosen.isAfter(_oneYearAfter(current))) {
        helpText = l10n.scheduleErrorDateOutOfRange;
      } else if (chosen.isBefore(current.add(_shortestLead))) {
        helpText = l10n.scheduleErrorTimeInPast;
      } else {
        return chosen;
      }
      initialTime = time;
    }
    return null;
  }

  DateTime _oneYearAfter(DateTime moment) => DateTime(
    moment.year + 1,
    moment.month,
    moment.day,
    moment.hour,
    moment.minute,
    moment.second,
  );
}
