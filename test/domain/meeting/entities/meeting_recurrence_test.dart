import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/domain/meeting/entities/meeting.dart';
import 'package:twake_chat/domain/meeting/entities/meeting_recurrence.dart';

void main() {
  const override = {
    'recurrence_id': '2026-01-12T10:00:00',
    'start': '2026-01-13T10:00:00',
    'end': '2026-01-13T11:00:00',
    'cancelled': false,
  };

  Map<String, Object?> content([Map<String, Object?> extra = const {}]) => {
    'rrule': 'FREQ=WEEKLY;BYDAY=MO',
    'exdates': ['2026-01-19T10:00:00'],
    'overrides': [override],
    ...extra,
  };

  Meeting meetingWith(Object? recurrence) => Meeting.fromContent({
    'title': 'Weekly',
    'start': '2026-01-05T09:00:00Z',
    'end': '2026-01-05T10:00:00Z',
    'time_zone': 'Europe/Paris',
    'recurrence': recurrence,
  })!;

  test('reads the recurrence and the zone of a meeting', () {
    final meeting = meetingWith(content());

    expect(meeting.timeZone, 'Europe/Paris');
    expect(meeting.recurrence!.excludedDates, ['2026-01-19T10:00:00']);
    expect(
      meeting.recurrence!.overrides.single,
      const MeetingOverride(
        recurrenceId: '2026-01-12T10:00:00',
        start: '2026-01-13T10:00:00',
        end: '2026-01-13T11:00:00',
        isCancelled: false,
      ),
    );
  });

  for (final recurrence in <Object?>[
    null,
    'FREQ=WEEKLY',
    const <Object?>[],
    const <String, Object?>{},
    content({'rrule': 3}),
    content({'exdates': null}),
    content({'exdates': 'none'}),
    content({
      'exdates': [3],
    }),
    content({
      'exdates': ['2' * 33],
    }),
    content({'overrides': null}),
    content({
      'overrides': [null],
    }),
    content({
      'overrides': [
        {...override, 'cancelled': 'no'},
      ],
    }),
    content({
      'overrides': [
        {...override, 'recurrence_id': null},
      ],
    }),
  ]) {
    test('keeps the meeting without the recurrence $recurrence', () {
      expect(meetingWith(recurrence).recurrence, isNull);
    });
  }

  for (final rule in [
    '',
    'FREQ=HOURLY',
    'FREQ=daily',
    'FREQ=DAILY;BYHOUR=9,15',
    'FREQ=YEARLY;BYWEEKNO=20',
    'FREQ=YEARLY;BYYEARDAY=100',
    'FREQ=DAILY;COUNT=3;UNTIL=20260301',
    'FREQ=DAILY;BYDAY=2MO',
    'FREQ=WEEKLY;BYDAY=-1FR',
    'FREQ=WEEKLY;BYMONTHDAY=15',
    'FREQ=DAILY;FREQ=WEEKLY',
    'FREQ=DAILY;X-FOO=1',
    'FREQ=DAILY;',
    'FREQ=DAILY;COUNT',
    'FREQ=DAILY;COUNT=3=3',
    'INTERVAL=2;COUNT=5',
    'FREQ=DAILY;INTERVAL=0',
    'FREQ=DAILY;COUNT=0',
    'FREQ=DAILY;UNTIL=2026-03-01',
    'FREQ=WEEKLY;UNTIL=20260230',
    'FREQ=WEEKLY;UNTIL=20261301T100000Z',
    'FREQ=WEEKLY;UNTIL=20260301T250000Z',
    'FREQ=WEEKLY;UNTIL=20260301T106000',
    'FREQ=YEARLY;BYMONTH=13',
    'FREQ=YEARLY;BYMONTH=-1',
    'FREQ=MONTHLY;BYMONTHDAY=0',
    'FREQ=MONTHLY;BYMONTHDAY=-32',
    'FREQ=MONTHLY;BYDAY=0MO',
    'FREQ=MONTHLY;BYDAY=XX',
    'FREQ=MONTHLY;BYDAY=MO;BYSETPOS=0',
    'FREQ=WEEKLY;WKST=1',
    'FREQ=DAILY;BYMONTH=${'1,' * 500}1',
  ]) {
    test('drops the rule "$rule"', () {
      expect(MeetingRecurrence.fromContent(content({'rrule': rule})), isNull);
    });
  }
}
