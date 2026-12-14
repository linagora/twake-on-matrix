import 'package:flutter/material.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/utils/twake_snackbar.dart';

class ScheduleMessagePicker {
  const ScheduleMessagePicker({DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  final DateTime Function() _clock;

  static const _firstSuggestion = Duration(minutes: 15);
  static const _shortestLead = Duration(minutes: 1);
  static const _farthestDay = Duration(days: 365);

  Future<DateTime?> pick(BuildContext context) async {
    final now = _clock();
    final today = DateTime(now.year, now.month, now.day);
    final suggestion = now.add(_firstSuggestion);
    final day = await showDatePicker(
      context: context,
      initialDate: DateTime(suggestion.year, suggestion.month, suggestion.day),
      firstDate: today,
      lastDate: today.add(_farthestDay),
      errorInvalidText: L10n.of(context)!.scheduleErrorDateOutOfRange,
    );
    if (day == null) return null;
    var initialTime = TimeOfDay.fromDateTime(suggestion);
    while (context.mounted) {
      final time = await showTimePicker(
        context: context,
        initialTime: initialTime,
      );
      if (time == null) return null;
      final chosen = DateTime(
        day.year,
        day.month,
        day.day,
        time.hour,
        time.minute,
      );
      if (!chosen.isBefore(_clock().add(_shortestLead))) return chosen;
      initialTime = time;
      if (!context.mounted) return null;
      TwakeSnackBar.showError(
        context,
        L10n.of(context)!.scheduleErrorTimeInPast,
      );
    }
    return null;
  }
}
