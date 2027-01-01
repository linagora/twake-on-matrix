import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:twake_chat/domain/meeting/entities/meeting_recurrence.dart';

part 'meeting.freezed.dart';

@freezed
abstract class Meeting with _$Meeting {
  const Meeting._();

  const factory Meeting({
    required String title,
    required DateTime start,
    required DateTime end,
    required bool isAllDay,
    Uri? videoConferenceUrl,
    Uri? calendarUrl,
    @Default('') String timeZone,
    MeetingRecurrence? recurrence,
  }) = _Meeting;

  static const contentKey = 'app.twake.chat.meeting';

  static const _maxTitleLength = 200;

  static final _whitespace = RegExp(r'\s+');

  static final _isoDate = RegExp(
    r'^\d{4}-(0[1-9]|1[0-2])-(0[1-9]|[12]\d|3[01])'
    r'(T([01]\d|2[0-3]):[0-5]\d(:[0-5]\d(\.\d+)?)?'
    r'(Z|[+-]([01]\d|2[0-3]):?[0-5]\d)?)?$',
  );

  static Meeting? fromContent(Object? content) {
    if (content is! Map) return null;
    final title = content['title'];
    if (title is! String) return null;
    final isAllDay = content['all_day'] == true;
    final start = _dateOf(content['start'], isAllDay: isAllDay);
    final end = _dateOf(content['end'], isAllDay: isAllDay);
    if (start == null || end == null) return null;
    if (start.isAfter(end)) return null;
    final timeZone = content['time_zone'];
    return Meeting(
      title: _oneLine(title),
      start: start,
      end: end,
      isAllDay: isAllDay,
      videoConferenceUrl: _webLinkOf(content['video_conference_url']),
      calendarUrl: _webLinkOf(content['url']),
      timeZone: timeZone is String ? timeZone : '',
      recurrence: MeetingRecurrence.fromContent(content['recurrence']),
    );
  }

  bool isJoinOnOrigin(String? baseUrl) {
    final link = videoConferenceUrl;
    final base = _webLinkOf(baseUrl);
    return link != null && base != null && link.origin == base.origin;
  }

  static String _oneLine(String title) => String.fromCharCodes(
    title.replaceAll(_whitespace, ' ').trim().runes.take(_maxTitleLength),
  );

  static DateTime? _dateOf(Object? value, {required bool isAllDay}) {
    if (value is! String || !_isoDate.hasMatch(value)) return null;
    final day = _calendarDayOf(value);
    if (day == null || isAllDay) return day;
    return DateTime.tryParse(value);
  }

  static DateTime? _calendarDayOf(String value) {
    final month = int.parse(value.substring(5, 7));
    final dayOfMonth = int.parse(value.substring(8, 10));
    final day = DateTime.utc(
      int.parse(value.substring(0, 4)),
      month,
      dayOfMonth,
    );
    return day.month == month && day.day == dayOfMonth ? day : null;
  }

  static Uri? _webLinkOf(Object? value) {
    if (value is! String) return null;
    final link = Uri.tryParse(value);
    if (link == null || link.host.isEmpty) return null;
    return link.isScheme('https') || link.isScheme('http') ? link : null;
  }
}
