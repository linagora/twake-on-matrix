import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:twake_chat/domain/meeting/entities/meeting.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/presentation/extensions/meeting/meeting_time_zone_extension.dart';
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
    final hasLinks =
        meeting.videoConferenceUrl != null || meeting.calendarUrl != null;

    return _MeetingCard(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _MeetingBand(meeting: meeting),
          if (hasLinks)
            _MeetingLinks(meeting: meeting, meetBaseUrl: meetBaseUrl),
        ],
      ),
    );
  }
}

class UnavailableMeetingContent extends StatelessWidget {
  const UnavailableMeetingContent({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final textTheme = theme.extension<LinagoraTextThemeExtension>()!;
    final onSurface = theme.colorScheme.onSurface;

    return _MeetingCard(
      child: _MeetingTint(
        child: Row(
          children: [
            Icon(Icons.event_busy_outlined, color: onSurface),
            const SizedBox(width: _MeetingBand._tileGap),
            Expanded(
              child: Text(
                L10n.of(context)!.roomMeetingDetailsUnavailable,
                style: textTheme.bodyMedium4.copyWith(color: onSurface),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MeetingCard extends StatelessWidget {
  static const _width = 400.0;
  static const _borderRadius = 16.0;

  final Widget child;

  const _MeetingCard({required this.child});

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Container(
      width: _width,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: colorScheme.surface,
        borderRadius: BorderRadius.circular(_borderRadius),
        border: Border.all(color: colorScheme.outlineVariant),
      ),
      child: child,
    );
  }
}

class _MeetingTint extends StatelessWidget {
  static const _tintOpacity = 0.16;
  static const _padding = 14.0;

  final Widget child;

  const _MeetingTint({required this.child});

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: LinagoraSysColors.material().warning.withValues(alpha: _tintOpacity),
    child: Padding(padding: const EdgeInsets.all(_padding), child: child),
  );
}

class _MeetingBand extends StatelessWidget {
  final Meeting meeting;

  static const _tileGap = 12.0;
  static const _lineGap = 4.0;

  const _MeetingBand({required this.meeting});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final textTheme = theme.extension<LinagoraTextThemeExtension>()!;
    final sysColors = LinagoraSysColors.material();
    final onSurface = theme.colorScheme.onSurface;
    final shown = meeting.isAllDay ? meeting.start : meeting.start.toLocal();
    final zone = meeting.isAllDay ? null : _zones(context, shown);

    return _MeetingTint(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          LinagoraEventDateIcon(
            month: DateFormat.MMM(
              Localizations.localeOf(context).toString(),
            ).format(shown),
            day: '${shown.day}',
          ),
          const SizedBox(width: _tileGap),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  meeting.title,
                  style: textTheme.titleSemibold.copyWith(color: onSurface),
                ),
                const SizedBox(height: _lineGap),
                Text(
                  _when(context),
                  style: textTheme.bodyMedium4.copyWith(color: onSurface),
                ),
                if (zone != null) ...[
                  const SizedBox(height: _lineGap),
                  Text(
                    zone,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: sysColors.onWarning,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  String _zones(BuildContext context, DateTime start) => start
      .zonesUntil(meeting.end.toLocal())
      .map((local) => _zoneOf(context, local))
      .join(' – ');

  String _zoneOf(BuildContext context, DateTime local) {
    final offset = local.timeZoneOffset.utcOffsetLabel;
    final name = local.timeZoneName.timeZoneAbbreviation;
    if (name == null) return offset;
    return L10n.of(context)!.meetingTimeZone(name, offset);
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
}

class _MeetingLinks extends StatelessWidget {
  final Meeting meeting;
  final String? meetBaseUrl;

  static const _padding = EdgeInsets.symmetric(horizontal: 16, vertical: 12);
  static const _rowGap = 10.0;
  static const _copyGap = 8.0;

  const _MeetingLinks({required this.meeting, required this.meetBaseUrl});

  @override
  Widget build(BuildContext context) {
    final videoUrl = meeting.videoConferenceUrl;
    final calendarUrl = meeting.calendarUrl;

    return Padding(
      padding: _padding,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (videoUrl != null) _videoRow(context, videoUrl),
          if (videoUrl != null && calendarUrl != null)
            const SizedBox(height: _rowGap),
          if (calendarUrl != null) ..._calendar(context, calendarUrl),
        ],
      ),
    );
  }

  LinagoraButtonSize _buttonSize(BuildContext context) =>
      ResponsiveUtils().isMobile(context)
      ? LinagoraButtonSize.xs
      : LinagoraButtonSize.m;

  Widget _videoRow(BuildContext context, Uri videoUrl) {
    final l10n = L10n.of(context)!;
    return Row(
      children: [
        Expanded(
          child: meeting.isJoinOnOrigin(meetBaseUrl)
              ? LinagoraButton(
                  label: l10n.meetingJoin,
                  icon: Icons.videocam_outlined,
                  size: _buttonSize(context),
                  width: double.infinity,
                  onPressed: () => _open(context, videoUrl),
                )
              : Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: LinagoraButton(
                    label: _hostOf(videoUrl),
                    icon: Icons.videocam_outlined,
                    size: _buttonSize(context),
                    variant: LinagoraButtonVariant.text,
                    onPressed: () => _open(context, videoUrl),
                  ),
                ),
        ),
        const SizedBox(width: _copyGap),
        LinagoraIconButton(
          tooltip: l10n.copyLink,
          icon: Icons.content_copy,
          onPressed: () => _copy(context, videoUrl),
        ),
      ],
    );
  }

  List<Widget> _calendar(BuildContext context, Uri calendarUrl) {
    final theme = Theme.of(context);
    final hostStyle = theme
        .extension<LinagoraTextThemeExtension>()!
        .bodyMedium3
        .copyWith(color: theme.colorScheme.onSurfaceVariant);
    return [
      Center(
        child: LinagoraButton(
          label: L10n.of(context)!.meetingSeeInCalendar,
          icon: Icons.event_outlined,
          size: _buttonSize(context),
          variant: LinagoraButtonVariant.text,
          onPressed: () => _open(context, calendarUrl),
        ),
      ),
      const SizedBox(height: LinagoraSpacing.base / 2),
      Text(_hostOf(calendarUrl), style: hostStyle, textAlign: TextAlign.center),
    ];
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
