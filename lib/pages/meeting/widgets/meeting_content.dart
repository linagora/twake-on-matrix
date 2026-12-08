import 'package:flutter/material.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:twake_chat/domain/meeting/entities/meeting.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/utils/clipboard.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';
import 'package:twake_chat/utils/twake_snackbar.dart';
import 'package:twake_chat/utils/url_launcher.dart';

class MeetingContent extends StatelessWidget {
  final Meeting meeting;
  final String? meetBaseUrl;

  const MeetingContent({
    super.key,
    required this.meeting,
    required this.meetBaseUrl,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context)!;
    final theme = Theme.of(context);
    final textTheme = theme.extension<LinagoraTextThemeExtension>()!;
    final compact = ResponsiveUtils().isMobile(context);
    final buttonSize = compact ? LinagoraButtonSize.xs : LinagoraButtonSize.m;
    final textStyle = textTheme.bodyMedium4.copyWith(
      color: theme.colorScheme.onSurface,
    );
    final hostStyle = textTheme.bodyMedium3.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final videoUrl = meeting.videoConferenceUrl;
    final calendarUrl = meeting.calendarUrl;

    return IntrinsicWidth(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            meeting.title,
            style: textStyle.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: LinagoraSpacing.base / 2),
          Text(_when(context), style: textStyle),
          if (videoUrl != null) ...[
            const SizedBox(height: LinagoraSpacing.base),
            OverflowBar(
              spacing: LinagoraSpacing.base,
              overflowSpacing: LinagoraSpacing.base,
              overflowAlignment: OverflowBarAlignment.start,
              children: [
                LinagoraButton(
                  label: l10n.copyLink,
                  icon: Icons.content_copy,
                  size: buttonSize,
                  variant: LinagoraButtonVariant.outlined,
                  onPressed: () => _copy(context, videoUrl),
                ),
                if (meeting.isJoinOnOrigin(meetBaseUrl))
                  LinagoraButton(
                    label: l10n.meetingJoin,
                    icon: Icons.videocam_outlined,
                    size: buttonSize,
                    onPressed: () => _open(context, videoUrl),
                  )
                else
                  TextButton(
                    onPressed: () => _open(context, videoUrl),
                    child: Text(_hostOf(videoUrl)),
                  ),
              ],
            ),
          ],
          if (calendarUrl != null) ...[
            const SizedBox(height: LinagoraSpacing.base),
            LinagoraButton(
              label: l10n.meetingSeeInCalendar,
              icon: Icons.event_outlined,
              size: buttonSize,
              variant: LinagoraButtonVariant.outlined,
              onPressed: () => _open(context, calendarUrl),
            ),
            const SizedBox(height: LinagoraSpacing.base / 2),
            Text(_hostOf(calendarUrl), style: hostStyle),
          ],
        ],
      ),
    );
  }

  String _when(BuildContext context) =>
      meeting.isAllDay ? _days(context) : _hours(context);

  String _days(BuildContext context) {
    final localizations = MaterialLocalizations.of(context);
    final first = localizations.formatFullDate(meeting.start);
    final lastDay = meeting.end.subtract(const Duration(days: 1));
    if (!lastDay.isAfter(meeting.start)) return first;
    return '$first – ${localizations.formatFullDate(lastDay)}';
  }

  String _hours(BuildContext context) {
    final localizations = MaterialLocalizations.of(context);
    final start = meeting.start.toLocal();
    final end = meeting.end.toLocal();
    String time(DateTime date) => localizations.formatTimeOfDay(
      TimeOfDay.fromDateTime(date),
      alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
    );
    final day = localizations.formatFullDate(start);
    if (DateUtils.isSameDay(start, end)) {
      return '$day · ${time(start)} – ${time(end)}';
    }
    return '$day ${time(start)} – '
        '${localizations.formatFullDate(end)} ${time(end)}';
  }

  String _hostOf(Uri link) =>
      link.hasPort ? '${link.host}:${link.port}' : link.host;

  void _open(BuildContext context, Uri link) =>
      UrlLauncher(context, url: link.toString()).launchUrl();

  Future<void> _copy(BuildContext context, Uri link) async {
    await TwakeClipboard.instance.copyText(link.toString());
    if (context.mounted) {
      TwakeSnackBar.show(context, L10n.of(context)!.copiedToClipboard);
    }
  }
}
