import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/domain/meeting/entities/meeting.dart';

void main() {
  Map<String, Object?> content([Map<String, Object?> extra = const {}]) => {
    'uid': 'event-1',
    'title': 'Roadmap review',
    'start': '2026-11-12T09:00:00Z',
    'end': '2026-11-12T10:00:00Z',
    'all_day': false,
    'time_zone': 'Europe/Paris',
    'video_conference_url': 'https://meet.example.com/abc-defg-hij',
    'url': 'https://calendar.example.com/events/event-1',
    ...extra,
  };

  Meeting? read([Map<String, Object?> extra = const {}]) =>
      Meeting.fromContent(content(extra));

  test('reads a meeting', () {
    final meeting = read()!;

    expect(meeting.title, 'Roadmap review');
    expect(meeting.start, DateTime.utc(2026, 11, 12, 9));
    expect(meeting.end, DateTime.utc(2026, 11, 12, 10));
    expect(meeting.isAllDay, isFalse);
    expect(
      meeting.videoConferenceUrl,
      Uri.parse('https://meet.example.com/abc-defg-hij'),
    );
    expect(
      meeting.calendarUrl,
      Uri.parse('https://calendar.example.com/events/event-1'),
    );
  });

  test('reads an offset as the same instant', () {
    final meeting = read({'start': '2026-11-12T10:00:00.000+01:00'})!;

    expect(meeting.start, DateTime.utc(2026, 11, 12, 9));
  });

  for (final value in <Object?>[null, 'text', 3, const <Object?>[]]) {
    test('is no meeting when the key holds $value', () {
      expect(Meeting.fromContent(value), isNull);
    });
  }

  for (final title in <Object?>[null, 3]) {
    test('is no meeting with the title $title', () {
      expect(read({'title': title}), isNull);
    });
  }

  test('cuts the title at 200 characters without splitting one', () {
    final meeting = read({'title': '${'a' * 199}😀tail'})!;

    expect(meeting.title, '${'a' * 199}😀');
  });

  test('keeps the title on one line', () {
    final meeting = read({'title': ' Sync\n\nmeet.example.com x '})!;

    expect(meeting.title, 'Sync meet.example.com x');
  });

  for (final date in <Object?>[
    null,
    1763000000,
    'tomorrow',
    '2026-13-01T09:00:00Z',
    '2026-11-32T09:00:00Z',
    '2026-11-12T25:00:00Z',
    '2026-02-30T09:00:00Z',
    '2026-02-29',
    '2026-04-31T09:00:00+02:00',
    '999999-01-01',
  ]) {
    test('is no meeting with the start $date', () {
      expect(read({'start': date}), isNull);
    });

    test('is no meeting with the end $date', () {
      expect(read({'end': date}), isNull);
    });
  }

  test('is no meeting when it ends before it starts', () {
    expect(read({'end': '2026-11-12T08:59:59Z'}), isNull);
  });

  test('is a meeting when it ends as it starts', () {
    expect(read({'end': '2026-11-12T09:00:00Z'}), isNotNull);
  });

  for (final allDay in <Object?>[null, 'true', 1]) {
    test('is a timed meeting when all_day is $allDay', () {
      expect(read({'all_day': allDay})!.isAllDay, isFalse);
    });
  }

  for (final dates in [
    ('2026-11-21', '2026-11-22'),
    ('2026-11-21T00:00:00', '2026-11-22T00:00:00'),
    ('2026-11-21T00:00:00Z', '2026-11-22T00:00:00Z'),
    ('2026-11-21T00:00:00+01:00', '2026-11-22T00:00:00+01:00'),
    ('2026-11-21T23:00:00-05:00', '2026-11-22T23:00:00-05:00'),
  ]) {
    test('keeps the days of an all-day meeting for ${dates.$1}', () {
      final meeting = read({
        'all_day': true,
        'start': dates.$1,
        'end': dates.$2,
      })!;

      expect(meeting.start, DateTime.utc(2026, 11, 21));
      expect(meeting.end, DateTime.utc(2026, 11, 22));
    });
  }

  for (final allDay in [true, false]) {
    for (final start in [
      '2026-11-21T00:00:00+99:99',
      '2026-11-21T00:00:00+24:00',
      '2026-11-21T00:00:00-01:60',
      '2026-11-21T00:00:00+0160',
    ]) {
      test('drops a meeting starting $start when all_day is $allDay', () {
        final meeting = read({
          'all_day': allDay,
          'start': start,
          'end': '2026-11-22T00:00:00Z',
        });

        expect(meeting, isNull);
      });
    }
  }

  test('keeps only the days of an all-day meeting', () {
    final meeting = read({
      'all_day': true,
      'start': '2026-11-21T00:00:00Z',
      'end': '2026-11-22T00:00:01Z',
    })!;

    expect(meeting.end, DateTime.utc(2026, 11, 22));
  });

  for (final link in <Object?>[
    null,
    3,
    '',
    'javascript:alert(1)',
    'file:///etc/passwd',
    'twake.chat://open',
    'meet.example.com/abc',
    'https:abc',
    'https:///abc',
    'https://[',
  ]) {
    test('drops the link $link', () {
      final meeting = read({'video_conference_url': link, 'url': link})!;

      expect(meeting.videoConferenceUrl, isNull);
      expect(meeting.calendarUrl, isNull);
    });
  }

  test('keeps an http link', () {
    final meeting = read({'url': 'http://calendar.example.com/e'})!;

    expect(meeting.calendarUrl, Uri.parse('http://calendar.example.com/e'));
  });

  group('join on the Meet origin', () {
    bool isOnMeet(String? link, String? meetBaseUrl) =>
        read({'video_conference_url': link})!.isJoinOnOrigin(meetBaseUrl);

    test('is true for a link of that origin', () {
      expect(
        isOnMeet('https://meet.example.com/a', 'https://meet.example.com'),
        isTrue,
      );
      expect(
        isOnMeet(
          'HTTPS://Meet.Example.com:443/a',
          'https://meet.example.com/base',
        ),
        isTrue,
      );
    });

    for (final link in [
      'http://meet.example.com/a',
      'https://meet.example.com:8443/a',
      'https://meet.example.com.evil.com/a',
      'https://meet.example.com@evil.com/a',
      r'https://evil.com\@meet.example.com/a',
      'https://example.com/a',
    ]) {
      test('is false for $link', () {
        expect(isOnMeet(link, 'https://meet.example.com'), isFalse);
      });
    }

    for (final base in [null, '', 'meet.example.com', 'https:abc']) {
      test('is false with the Meet url $base', () {
        expect(isOnMeet('https://meet.example.com/a', base), isFalse);
      });
    }

    test('is false without a link', () {
      expect(isOnMeet(null, 'https://meet.example.com'), isFalse);
    });
  });
}
