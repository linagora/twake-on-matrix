import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/domain/poll/entities/new_poll.dart';
import 'package:twake_chat/pages/poll/widgets/new_poll_sheet.dart';

import 'poll_test_app.dart';

class _Sheet {
  _Sheet(this.tester);

  final WidgetTester tester;
  NewPoll? result;
  var closed = false;

  Future<void> open() async {
    await tester.pumpWidget(
      PollTestApp(
        child: Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              result = await showModalBottomSheet<NewPoll>(
                context: context,
                isScrollControlled: true,
                builder: (_) => const NewPollSheet(),
              );
              closed = true;
            },
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  Future<void> type(Key key, String text) async {
    await tester.enterText(find.byKey(key), text);
    await tester.pump();
  }

  bool get canCreate =>
      tester.widget<FilledButton>(find.byKey(NewPollSheet.createKey)).enabled;
}

void main() {
  testWidgets('enables Create only for a valid poll', _validation);
  testWidgets('returns the poll with multiple answers', _createsMultiple);
  testWidgets('adds and removes options', _addsAndRemoves);
}

Future<void> _validation(WidgetTester tester) async {
  final sheet = _Sheet(tester);
  await sheet.open();
  expect(sheet.canCreate, isFalse);
  await sheet.type(NewPollSheet.questionKey, 'Lunch?');
  await sheet.type(NewPollSheet.optionKey(0), 'Pizza');
  expect(sheet.canCreate, isFalse);
  await sheet.type(NewPollSheet.optionKey(1), 'Sushi');
  expect(sheet.canCreate, isTrue);
}

Future<void> _createsMultiple(WidgetTester tester) async {
  final sheet = _Sheet(tester);
  await sheet.open();
  await sheet.type(NewPollSheet.questionKey, ' Lunch? ');
  await sheet.type(NewPollSheet.optionKey(0), 'Pizza');
  await sheet.type(NewPollSheet.optionKey(1), 'Sushi');
  await tester.tap(find.byKey(NewPollSheet.multipleKey));
  await tester.pump();
  await tester.tap(find.byKey(NewPollSheet.createKey));
  await tester.pumpAndSettle();
  expect(sheet.closed, isTrue);
  expect(
    sheet.result,
    const NewPoll(
      question: 'Lunch?',
      options: ['Pizza', 'Sushi'],
      maxSelections: 2,
    ),
  );
}

Future<void> _addsAndRemoves(WidgetTester tester) async {
  final sheet = _Sheet(tester);
  await sheet.open();
  expect(find.byTooltip('Remove option 1'), findsNothing);
  await tester.tap(find.byKey(NewPollSheet.addOptionKey));
  await tester.pump();
  expect(find.byKey(NewPollSheet.optionKey(2)), findsOneWidget);
  await tester.tap(find.byTooltip('Remove option 3'));
  await tester.pump();
  expect(find.byKey(NewPollSheet.optionKey(2)), findsNothing);
}
