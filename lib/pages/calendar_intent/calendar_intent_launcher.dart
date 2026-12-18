import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:matrix/matrix.dart' show Logs;
import 'package:twake_chat/data/calendar/calendar_intent_source.dart';
import 'package:twake_chat/domain/drive/exceptions/drive_exception.dart';
import 'package:twake_chat/pages/calendar_intent/calendar_intent_page.dart';
import 'package:twake_chat/providers/drive_config_provider.dart';
import 'package:twake_chat/providers/drive_session_provider.dart';
import 'package:twake_chat/utils/dialog/twake_dialog.dart';
import 'package:twake_chat/utils/twake_snackbar.dart';

/// Signs in to the workplace, opens the Calendar "create event" intent for
/// [createEvent]'s attendee and tells the user how it ended.
class CalendarIntentLauncher {
  const CalendarIntentLauncher(this._ref);

  final WidgetRef _ref;

  Future<void> createEvent(BuildContext context, {String? email}) async {
    final navigator = Navigator.of(context, rootNavigator: true);
    final attendees = [?email];
    // Read before any await: the row that owns the ref may be gone after.
    final ssoIssuer = Uri.tryParse(_ref.read(driveConfigProvider).ssoUrl);
    final loading = TwakeDialog.showLoadingDialog(context);
    final CalendarIntent intent;
    try {
      intent = await _createIntent(attendees);
    } on _SilentStop {
      return;
    } on CalendarIntentFailure catch (e) {
      if (context.mounted) _showFailure(context, e.reason);
      return;
    } finally {
      if (loading.isActive) loading.navigator?.removeRoute(loading);
    }
    final outcome = await navigator.push<CalendarIntentOutcome>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => CalendarIntentPage(
          intent: intent,
          attendees: attendees,
          ssoIssuer: ssoIssuer,
        ),
      ),
    );
    if (!context.mounted) return;
    switch (outcome) {
      case CalendarIntentDone(:final eventId):
        Logs().i(
          'CalendarIntentLauncher: event created, has id ${eventId != null}',
        );
        TwakeSnackBar.show(context, 'Event created');
      case CalendarIntentError(:final reason):
        _showFailure(context, reason);
      case CalendarIntentCancelled() || null:
        break;
    }
  }

  Future<CalendarIntent> _createIntent(List<String> attendees) async {
    // Read before any await: the row that owns the ref may be gone after.
    final sessions = _ref.read(driveSessionProvider.notifier);
    final source = _ref.read(CalendarIntentProviders.source);
    try {
      final session = await sessions.obtain();
      return await source.createEventIntent(
        session: session,
        renewSession: sessions.renew,
        attendees: attendees,
      );
    } on DriveSignInCancelled {
      throw const _SilentStop();
    } on DriveSessionSuperseded {
      throw const _SilentStop();
    } on DriveException catch (e) {
      Logs().w('CalendarIntentLauncher: no session, ${e.runtimeType}');
      throw const CalendarWorkplaceUnavailable();
    }
  }

  void _showFailure(BuildContext context, String reason) =>
      TwakeSnackBar.show(context, 'Could not create event: $reason');
}

/// The user stopped the sign-in, or the account changed: nothing to show.
final class _SilentStop implements Exception {
  const _SilentStop();
}
