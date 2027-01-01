import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/data/meeting/datasources_impl/time_zone_offsets_source_impl.dart';
import 'package:twake_chat/domain/meeting/entities/meeting.dart';
import 'package:twake_chat/domain/meeting/policy/meeting_occurrence_policy.dart';

typedef _Case = ({String name, String rule, String now, String shown});

void main() {
  final policy = MeetingOccurrencePolicy(TimeZoneOffsetsSourceImpl());

  /// Mondays at 10:00 in Paris, from 5 January 2026, for an hour.
  Meeting series(
    String rule, {
    List<Object?> exdates = const [],
    List<Object?> overrides = const [],
    Map<String, Object?> extra = const {},
  }) => Meeting.fromContent({
    'title': 'Weekly',
    'start': '2026-01-05T09:00:00Z',
    'end': '2026-01-05T10:00:00Z',
    'all_day': false,
    'time_zone': 'Europe/Paris',
    'recurrence': {'rrule': rule, 'exdates': exdates, 'overrides': overrides},
    ...extra,
  })!;

  Map<String, Object?> change(
    String id, {
    String? start,
    String? end,
    bool cancelled = false,
  }) => {
    'recurrence_id': id,
    'start': start ?? id,
    'end': end ?? id,
    'cancelled': cancelled,
  };

  String shownAt(Meeting meeting, String now) => policy
      .shownAt(meeting, DateTime.parse(now))
      .start
      .toIso8601String()
      .replaceFirst(':00.000Z', 'Z');

  void check(List<_Case> cases) {
    for (final item in cases) {
      test(item.name, () {
        expect(shownAt(series(item.rule), item.now), item.shown);
      });
    }
  }

  group('a weekly series', () {
    check(const [
      (
        name: 'shows its first date before it starts',
        rule: 'FREQ=WEEKLY',
        now: '2025-12-01T00:00:00Z',
        shown: '2026-01-05T09:00Z',
      ),
      (
        name: 'shows the next date months later',
        rule: 'FREQ=WEEKLY;BYDAY=MO',
        now: '2026-03-10T12:00:00Z',
        shown: '2026-03-16T09:00Z',
      ),
      (
        name: 'shows the occurrence that is on',
        rule: 'FREQ=WEEKLY',
        now: '2026-01-12T09:59:59Z',
        shown: '2026-01-12T09:00Z',
      ),
      (
        name: 'goes on to the next one at the very end of an occurrence',
        rule: 'FREQ=WEEKLY',
        now: '2026-01-12T10:00:00Z',
        shown: '2026-01-19T09:00Z',
      ),
      (
        name: 'follows each day of its list',
        rule: 'FREQ=WEEKLY;BYDAY=MO,TH',
        now: '2026-01-13T00:00:00Z',
        shown: '2026-01-15T09:00Z',
      ),
      (
        name: 'keeps one week out of two',
        rule: 'FREQ=WEEKLY;INTERVAL=2',
        now: '2026-01-06T00:00:00Z',
        shown: '2026-01-19T09:00Z',
      ),
      (
        name: 'starts its weeks on the given day',
        rule: 'FREQ=WEEKLY;INTERVAL=2;WKST=SU;BYDAY=MO,SU',
        now: '2026-01-06T00:00:00Z',
        shown: '2026-01-18T09:00Z',
      ),
    ]);

    test('keeps the length of the meeting and is no series any more', () {
      final shown = policy.shownAt(
        series('FREQ=WEEKLY'),
        DateTime.utc(2026, 2, 1),
      );

      expect(shown.start, DateTime.utc(2026, 2, 2, 9));
      expect(shown.end, DateTime.utc(2026, 2, 2, 10));
      expect(shown.recurrence, isNull);
    });
  });

  group('another rule', () {
    check(const [
      (
        name: 'falls every third day',
        rule: 'FREQ=DAILY;INTERVAL=3',
        now: '2026-01-09T00:00:00Z',
        shown: '2026-01-11T09:00Z',
      ),
      (
        name: 'falls on the second Friday of the month',
        rule: 'FREQ=MONTHLY;BYDAY=2FR',
        now: '2026-02-01T00:00:00Z',
        shown: '2026-02-13T09:00Z',
      ),
      (
        name: 'falls on the last Monday of the month',
        rule: 'FREQ=MONTHLY;BYDAY=-1MO',
        now: '2026-02-01T00:00:00Z',
        shown: '2026-02-23T09:00Z',
      ),
      (
        name: 'falls on the last working day of the month',
        rule: 'FREQ=MONTHLY;BYDAY=MO,TU,WE,TH,FR;BYSETPOS=-1',
        now: '2026-02-01T00:00:00Z',
        shown: '2026-02-27T09:00Z',
      ),
      (
        name: 'skips the months without a 31st',
        rule: 'FREQ=MONTHLY;BYMONTHDAY=31',
        now: '2026-02-01T00:00:00Z',
        shown: '2026-03-31T08:00Z',
      ),
      (
        name: 'falls on the last day of the month',
        rule: 'FREQ=MONTHLY;BYMONTHDAY=-1',
        now: '2026-02-01T00:00:00Z',
        shown: '2026-02-28T09:00Z',
      ),
      (
        name: 'keeps its day and month every year',
        rule: 'FREQ=YEARLY',
        now: '2026-02-01T00:00:00Z',
        shown: '2027-01-05T09:00Z',
      ),
      (
        name: 'falls on the twentieth Monday of the year',
        rule: 'FREQ=YEARLY;BYDAY=20MO',
        now: '2026-02-01T00:00:00Z',
        shown: '2026-05-18T08:00Z',
      ),
    ]);
  });

  group('exceptions', () {
    const second = '2026-01-12T10:00:00';

    test('skip an excluded date', () {
      final meeting = series('FREQ=WEEKLY', exdates: [second]);

      expect(shownAt(meeting, '2026-01-06T00:00:00Z'), '2026-01-19T09:00Z');
    });

    test('skip a cancelled occurrence', () {
      final meeting = series(
        'FREQ=WEEKLY',
        overrides: [change(second, cancelled: true)],
      );

      expect(shownAt(meeting, '2026-01-06T00:00:00Z'), '2026-01-19T09:00Z');
    });

    test('still count in COUNT', () {
      final meeting = series('FREQ=WEEKLY;COUNT=3', exdates: [second]);

      expect(shownAt(meeting, '2026-02-10T00:00:00Z'), '2026-01-19T09:00Z');
    });

    test('that do not fit the series are ignored', () {
      final meeting = series(
        'FREQ=WEEKLY',
        exdates: ['2026-01-12', 'never'],
        overrides: [change('2026-01-12'), change('never')],
      );

      expect(shownAt(meeting, '2026-01-06T00:00:00Z'), '2026-01-12T09:00Z');
    });
  });

  group('a moved occurrence', () {
    Meeting movedTo(String start, String end) => series(
      'FREQ=WEEKLY',
      overrides: [change('2026-01-12T10:00:00', start: start, end: end)],
    );

    for (final (now, shown) in const [
      ('2026-01-06T00:00:00Z', '2026-01-13T14:00Z'),
      ('2026-01-12T12:00:00Z', '2026-01-13T14:00Z'),
      ('2026-01-13T15:59:59Z', '2026-01-13T14:00Z'),
      ('2026-01-13T16:00:00Z', '2026-01-19T09:00Z'),
    ]) {
      test('is shown at its new hours ($now)', () {
        final meeting = movedTo('2026-01-13T15:00:00', '2026-01-13T17:00:00');

        expect(shownAt(meeting, now), shown);
      });
    }

    test('gives its own end', () {
      final shown = policy.shownAt(
        movedTo('2026-01-13T15:00:00', '2026-01-13T17:00:00'),
        DateTime.utc(2026, 1, 6),
      );

      expect(shown.end, DateTime.utc(2026, 1, 13, 16));
    });

    test('waits for the occurrences that come before it', () {
      final meeting = movedTo('2026-01-20T15:00:00', '2026-01-20T16:00:00');

      expect(shownAt(meeting, '2026-01-06T00:00:00Z'), '2026-01-19T09:00Z');
      expect(shownAt(meeting, '2026-01-19T10:00:00Z'), '2026-01-20T14:00Z');
    });

    for (final (start, end) in const [
      ('bad', '2026-01-13T11:00:00'),
      ('2026-01-13T10:00:00', 'bad'),
      ('2026-01-32T10:00:00', '2026-01-32T11:00:00'),
      ('2026-01-13T24:00:00', '2026-01-13T25:00:00'),
      ('2026-01-13T15:00:00', '2026-01-13T14:00:00'),
    ]) {
      test('from $start to $end keeps the original one', () {
        final meeting = movedTo(start, end);

        expect(shownAt(meeting, '2026-01-06T00:00:00Z'), '2026-01-12T09:00Z');
        expect(shownAt(meeting, '2026-01-27T00:00:00Z'), '2026-02-02T09:00Z');
      });
    }

    test('is removed by a cancellation whose dates cannot be read', () {
      final meeting = series(
        'FREQ=WEEKLY',
        overrides: [
          change(
            '2026-01-12T10:00:00',
            start: 'bad',
            end: 'bad',
            cancelled: true,
          ),
        ],
      );

      expect(shownAt(meeting, '2026-01-06T00:00:00Z'), '2026-01-19T09:00Z');
    });
  });

  group('a series that ended shows its last occurrence', () {
    check(const [
      (
        name: 'after COUNT',
        rule: 'FREQ=WEEKLY;COUNT=3',
        now: '2026-06-01T00:00:00Z',
        shown: '2026-01-19T09:00Z',
      ),
      (
        name: 'after an UNTIL in UTC, its start included',
        rule: 'FREQ=WEEKLY;UNTIL=20260119T090000Z',
        now: '2030-06-01T00:00:00Z',
        shown: '2026-01-19T09:00Z',
      ),
      (
        name: 'after an UNTIL one second too early',
        rule: 'FREQ=WEEKLY;UNTIL=20260119T085959Z',
        now: '2026-06-01T00:00:00Z',
        shown: '2026-01-12T09:00Z',
      ),
      (
        name: 'after an UNTIL local to the meeting',
        rule: 'FREQ=WEEKLY;UNTIL=20260119T100000',
        now: '2026-06-01T00:00:00Z',
        shown: '2026-01-19T09:00Z',
      ),
      (
        name: 'after the whole day of an UNTIL without hours',
        rule: 'FREQ=WEEKLY;UNTIL=20260119',
        now: '2026-06-01T00:00:00Z',
        shown: '2026-01-19T09:00Z',
      ),
      (
        name: 'after an UNTIL before its first date',
        rule: 'FREQ=WEEKLY;UNTIL=20250101',
        now: '2026-06-01T00:00:00Z',
        shown: '2026-01-05T09:00Z',
      ),
      (
        name: 'years after a rule that fell only every four years',
        rule: 'FREQ=YEARLY;BYMONTH=2;BYMONTHDAY=29;UNTIL=20310101',
        now: '2040-01-01T00:00:00Z',
        shown: '2028-02-29T09:00Z',
      ),
    ]);

    test('when the last ones were cancelled', () {
      final meeting = series(
        'FREQ=WEEKLY;UNTIL=20260119',
        overrides: [change('2026-01-19T10:00:00', cancelled: true)],
      );

      expect(shownAt(meeting, '2026-06-01T00:00:00Z'), '2026-01-12T09:00Z');
    });

    test('when it was moved after the others', () {
      final meeting = series(
        'FREQ=WEEKLY;COUNT=3',
        overrides: [
          change(
            '2026-01-12T10:00:00',
            start: '2026-01-21T10:00:00',
            end: '2026-01-21T11:00:00',
          ),
        ],
      );

      expect(shownAt(meeting, '2026-06-01T00:00:00Z'), '2026-01-21T09:00Z');
    });

    test('unless every one was cancelled: the first date stays', () {
      final meeting = series(
        'FREQ=WEEKLY;COUNT=1',
        exdates: ['2026-01-05T10:00:00'],
      );

      expect(shownAt(meeting, '2026-06-01T00:00:00Z'), '2026-01-05T09:00Z');
    });
  });

  group('the change of time', () {
    check(const [
      (
        name: 'keeps 10:00 in Paris in summer',
        rule: 'FREQ=WEEKLY',
        now: '2026-03-24T00:00:00Z',
        shown: '2026-03-30T08:00Z',
      ),
      (
        name: 'keeps 10:00 in Paris back in winter',
        rule: 'FREQ=WEEKLY',
        now: '2026-10-20T00:00:00Z',
        shown: '2026-10-26T09:00Z',
      ),
    ]);

    for (final (zone, start, now, shown) in const [
      (
        'Europe/Paris',
        '2026-01-05T01:30:00Z',
        '2026-03-28T12:00:00Z',
        '2026-03-29T01:30Z',
      ),
      (
        'Europe/Paris',
        '2026-01-05T01:30:00Z',
        '2026-10-24T12:00:00Z',
        '2026-10-25T00:30Z',
      ),
      (
        'America/New_York',
        '2026-01-05T07:30:00Z',
        '2026-03-07T12:00:00Z',
        '2026-03-08T07:30Z',
      ),
    ]) {
      test('cuts the hour of an occurrence in $zone at $shown', () {
        final meeting = series(
          'FREQ=DAILY',
          extra: {'time_zone': zone, 'start': start, 'end': start},
        );

        expect(shownAt(meeting, now), shown);
      });
    }

    for (final (now, shown) in const [
      ('2026-10-25T01:15:00Z', '2026-10-25T01:30Z'),
      ('2026-10-25T02:00:00Z', '2026-11-01T01:30Z'),
    ]) {
      test('keeps a first date on an hour that occurs twice ($now)', () {
        final meeting = series(
          'FREQ=WEEKLY',
          extra: {
            'start': '2026-10-25T01:30:00Z',
            'end': '2026-10-25T02:00:00Z',
          },
        );

        expect(shownAt(meeting, now), shown);
      });
    }

    test('moves an excluded date with the hours', () {
      final meeting = series('FREQ=WEEKLY', exdates: ['2026-03-30T10:00:00']);

      expect(shownAt(meeting, '2026-03-24T00:00:00Z'), '2026-04-06T08:00Z');
    });

    test('is ignored in a zone that is not known', () {
      final meeting = series('FREQ=WEEKLY', extra: {'time_zone': 'Mars/Base'});

      expect(shownAt(meeting, '2026-03-24T00:00:00Z'), '2026-03-30T09:00Z');
    });
  });

  test('uses the day of the zone of the meeting', () {
    final meeting = series(
      'FREQ=WEEKLY;BYDAY=TU',
      extra: {
        'time_zone': 'Asia/Calcutta',
        'start': '2026-01-05T19:30:00Z',
        'end': '2026-01-05T20:30:00Z',
      },
    );

    expect(shownAt(meeting, '2026-01-06T00:00:00Z'), '2026-01-12T19:30Z');
  });

  group('an all-day series', () {
    Meeting allDay({
      List<Object?> exdates = const [],
      List<Object?> overrides = const [],
    }) => series(
      'FREQ=WEEKLY;COUNT=4',
      exdates: exdates,
      overrides: overrides,
      extra: {'all_day': true, 'start': '2026-01-05', 'end': '2026-01-07'},
    );

    for (final (now, shown) in const [
      ('2026-01-13T23:59:59Z', '2026-01-12T00:00Z'),
      ('2026-01-14T00:00:00Z', '2026-01-19T00:00Z'),
      ('2026-06-01T00:00:00Z', '2026-01-26T00:00Z'),
    ]) {
      test('shows its days at $now', () {
        expect(shownAt(allDay(), now), shown);
      });
    }

    test('reads exceptions given as dates', () {
      final meeting = allDay(
        exdates: ['2026-01-12'],
        overrides: [
          change('2026-01-19', start: '2026-01-21', end: '2026-01-22'),
        ],
      );

      expect(shownAt(meeting, '2026-01-08T00:00:00Z'), '2026-01-21T00:00Z');
    });
  });

  group('a hostile rule keeps the first date', () {
    for (final (rule, start) in const [
      ('FREQ=YEARLY;BYMONTH=2;BYMONTHDAY=30', '2026-01-05T09:00:00Z'),
      ('FREQ=MONTHLY;BYMONTH=2;BYMONTHDAY=30', '0001-01-01T09:00:00Z'),
      ('FREQ=DAILY;COUNT=999999', '0001-01-01T09:00:00Z'),
      ('FREQ=YEARLY;INTERVAL=99999', '9999-01-01T09:00:00Z'),
    ]) {
      test('$rule from $start', () {
        final meeting = series(rule, extra: {'start': start, 'end': start});
        final elapsed = Stopwatch()..start();

        expect(
          policy.shownAt(meeting, DateTime.utc(2026, 6)).start,
          meeting.start,
        );
        expect(elapsed.elapsed, lessThan(const Duration(seconds: 2)));
      });
    }
  });

  test('a meeting that is no series keeps its date', () {
    final meeting = series('', extra: {'recurrence': null});

    expect(policy.shownAt(meeting, DateTime.utc(2027)), same(meeting));
  });
}
