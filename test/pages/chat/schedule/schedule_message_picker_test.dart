import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/di/global/get_it_initializer.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/chat/schedule/schedule_message_picker.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';

final _now = DateTime(2026, 12, 14, 9, 30);

void main() {
  late DateTime? picked;
  var finished = false;

  setUp(() => getIt.registerSingleton(ResponsiveUtils()));
  tearDown(() => getIt.reset());

  Future<void> open(WidgetTester tester, {DateTime Function()? clock}) async {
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
                ).pick(context);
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

  testWidgets('starts on today and rejects days before it', (tester) async {
    await open(tester);

    final dialog = tester.widget<CalendarDatePicker>(
      find.byType(CalendarDatePicker),
    );
    expect(dialog.initialDate, DateTime(2026, 12, 14));
    expect(dialog.firstDate, DateTime(2026, 12, 14));
    expect(dialog.lastDate.isAfter(dialog.firstDate), isTrue);
  });

  testWidgets('returns the chosen day and time together', (tester) async {
    await open(tester);

    await tester.tap(find.text('16'));
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(find.byType(TimePickerDialog), findsOneWidget);
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();

    expect(finished, isTrue);
    expect(picked, DateTime(2026, 12, 16, 9, 45));
  });

  testWidgets('asks again for a time less than a minute ahead', (tester) async {
    final clock = [_now, DateTime(2026, 12, 14, 9, 45, 30), _now].iterator;
    await open(
      tester,
      clock: () {
        clock.moveNext();
        return clock.current;
      },
    );

    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();

    expect(find.text('Pick a time at least one minute ahead.'), findsOneWidget);
    expect(find.byType(TimePickerDialog), findsOneWidget);
    expect(finished, isFalse);

    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();

    expect(picked, DateTime(2026, 12, 14, 9, 45));
  });

  testWidgets('says the limit when a typed date is out of range', (
    tester,
  ) async {
    await open(tester);

    await tester.tap(find.byIcon(Icons.edit_outlined));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '12/14/2028');
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();

    expect(
      find.text('Pick a date from today to one year ahead.'),
      findsOneWidget,
    );
    expect(finished, isFalse);
  });

  testWidgets('returns null when the date picker is dismissed', (tester) async {
    await open(tester);

    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    expect(finished, isTrue);
    expect(picked, isNull);
    expect(find.byType(TimePickerDialog), findsNothing);
  });

  testWidgets('returns null when the time picker is dismissed', (tester) async {
    await open(tester);

    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    expect(finished, isTrue);
    expect(picked, isNull);
  });
}
