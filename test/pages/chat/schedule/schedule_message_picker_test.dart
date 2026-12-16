import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/di/global/get_it_initializer.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/chat/schedule/schedule_message_picker.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';

final _now = DateTime(2026, 12, 14, 9, 30);

class _PickerHarness {
  DateTime? picked;
  bool finished = false;

  Future<void> open(
    WidgetTester tester, {
    DateTime Function()? clock,
    DateTime? current,
  }) async {
    picked = null;
    finished = false;
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: L10n.localizationsDelegates,
        supportedLocales: L10n.supportedLocales,
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                picked = await ScheduleMessagePicker(
                  clock: clock ?? () => _now,
                ).pick(context, current: current);
                finished = true;
              },
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  Future<void> press(WidgetTester tester, String label) async {
    await tester.tap(find.text(label));
    await tester.pumpAndSettle();
  }
}

void main() {
  setUp(() => getIt.registerSingleton(ResponsiveUtils()));
  tearDown(() => getIt.reset());

  _chosenMomentTests(_PickerHarness());
  _limitTests(_PickerHarness());
}

void _chosenMomentTests(_PickerHarness harness) {
  testWidgets('returns the chosen day and time together', (tester) async {
    await harness.open(tester);

    await tester.tap(find.text('16'));
    await harness.press(tester, 'OK');
    expect(find.byType(TimePickerDialog), findsOneWidget);
    await harness.press(tester, 'OK');

    expect(harness.finished, isTrue);
    expect(harness.picked, DateTime(2026, 12, 16, 9, 45));
  });

  testWidgets('opens on the current time when it is still ahead', (
    tester,
  ) async {
    await harness.open(tester, current: DateTime(2026, 12, 16, 11, 20));

    final dialog = tester.widget<CalendarDatePicker>(
      find.byType(CalendarDatePicker),
    );
    expect(dialog.initialDate, DateTime(2026, 12, 16));
    await harness.press(tester, 'OK');
    await harness.press(tester, 'OK');

    expect(harness.finished, isTrue);
    expect(harness.picked, DateTime(2026, 12, 16, 11, 20));
  });

  testWidgets('opens on the current time on the last day, when it is before '
      'the same time one year ahead', (tester) async {
    await harness.open(tester, current: DateTime(2027, 12, 14, 9));

    await harness.press(tester, 'OK');
    await harness.press(tester, 'OK');

    expect(harness.finished, isTrue);
    expect(harness.picked, DateTime(2027, 12, 14, 9));
  });

  for (final (moment, current) in [
    ('in the past', DateTime(2026, 12, 13, 10)),
    ('under a minute ahead', DateTime(2026, 12, 14, 9, 30, 30)),
    ('over a year ahead', DateTime(2027, 12, 15, 10)),
  ]) {
    testWidgets('suggests a quarter of an hour ahead for a current time '
        '$moment', (tester) async {
      await harness.open(tester, current: current);

      await harness.press(tester, 'OK');
      await harness.press(tester, 'OK');

      expect(harness.finished, isTrue);
      expect(harness.picked, DateTime(2026, 12, 14, 9, 45));
    });
  }

  testWidgets('returns null when the date picker is dismissed', (tester) async {
    await harness.open(tester);

    await harness.press(tester, 'Cancel');

    expect(harness.finished, isTrue);
    expect(harness.picked, isNull);
    expect(find.byType(TimePickerDialog), findsNothing);
  });

  testWidgets('returns null when the time picker is dismissed', (tester) async {
    await harness.open(tester);

    await harness.press(tester, 'OK');
    await harness.press(tester, 'Cancel');

    expect(harness.finished, isTrue);
    expect(harness.picked, isNull);
  });
}

void _limitTests(_PickerHarness harness) {
  testWidgets('starts on today and rejects days before it', (tester) async {
    await harness.open(tester);

    final dialog = tester.widget<CalendarDatePicker>(
      find.byType(CalendarDatePicker),
    );
    expect(dialog.initialDate, DateTime(2026, 12, 14));
    expect(dialog.firstDate, DateTime(2026, 12, 14));
    expect(dialog.lastDate.isAfter(dialog.firstDate), isTrue);
  });

  testWidgets('ends on the same date one calendar year ahead across a leap '
      'day', (tester) async {
    await harness.open(tester, clock: () => DateTime(2027, 3, 1, 9, 30));

    final dialog = tester.widget<CalendarDatePicker>(
      find.byType(CalendarDatePicker),
    );
    expect(dialog.lastDate, DateTime(2028, 3, 1));
  });

  testWidgets('starts on tomorrow in the last minute of the day, when no '
      'time of today is a minute ahead', (tester) async {
    await harness.open(tester, clock: () => DateTime(2026, 12, 14, 23, 59, 30));

    final dialog = tester.widget<CalendarDatePicker>(
      find.byType(CalendarDatePicker),
    );
    expect(dialog.initialDate, DateTime(2026, 12, 15));
    expect(dialog.firstDate, DateTime(2026, 12, 15));
  });

  testWidgets('asks again for a time less than a minute ahead', (tester) async {
    final clock = [
      _now,
      DateTime(2026, 12, 14, 9, 45, 30),
      DateTime(2026, 12, 14, 9, 45, 30),
      DateTime(2026, 12, 14, 9, 45, 30),
    ].iterator;
    await harness.open(
      tester,
      clock: () {
        clock.moveNext();
        return clock.current;
      },
    );

    await harness.press(tester, 'OK');
    await harness.press(tester, 'OK');

    const message = 'Pick a time at least one minute ahead.';
    expect(
      find.descendant(
        of: find.byType(TimePickerDialog),
        matching: find.text(message),
      ),
      findsOneWidget,
    );
    expect(harness.finished, isFalse);

    await harness.press(tester, 'OK');

    expect(find.text(message), findsOneWidget);
    expect(harness.finished, isFalse);

    await tester.tap(find.byIcon(Icons.keyboard_outlined));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, '47');
    await harness.press(tester, 'OK');

    expect(harness.finished, isTrue);
    expect(harness.picked, DateTime(2026, 12, 14, 9, 47));
  });

  testWidgets('asks again for a time past one year ahead on the last day', (
    tester,
  ) async {
    await harness.open(tester);

    await tester.tap(find.byIcon(Icons.edit_outlined));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '12/14/2027');
    await harness.press(tester, 'OK');
    await harness.press(tester, 'OK');

    expect(
      find.descendant(
        of: find.byType(TimePickerDialog),
        matching: find.text('Pick a date from today to one year ahead.'),
      ),
      findsOneWidget,
    );
    expect(harness.finished, isFalse);

    await tester.tap(find.byIcon(Icons.keyboard_outlined));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, '9');
    await tester.enterText(find.byType(TextField).last, '00');
    await harness.press(tester, 'OK');

    expect(harness.picked, DateTime(2027, 12, 14, 9));
  });

  testWidgets('says the limit when a typed date is out of range', (
    tester,
  ) async {
    await harness.open(tester);

    await tester.tap(find.byIcon(Icons.edit_outlined));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '12/14/2028');
    await harness.press(tester, 'OK');

    expect(
      find.text('Pick a date from today to one year ahead.'),
      findsOneWidget,
    );
    expect(harness.finished, isFalse);
  });
}
