import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/widgets/swipeable.dart';

Future<ValueNotifier<List<int>>> _pumpRows(
  WidgetTester tester,
  Completer<bool> confirmation,
  void Function() onAsked,
) async {
  final rows = ValueNotifier<List<int>>([1, 2]);
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: ValueListenableBuilder<List<int>>(
          valueListenable: rows,
          builder: (context, ids, _) => ListView(
            children: [for (final id in ids) _row(id, confirmation, onAsked)],
          ),
        ),
      ),
    ),
  );
  return rows;
}

Widget _row(int id, Completer<bool> confirmation, void Function() onAsked) =>
    Swipeable(
      key: ValueKey(id),
      onSwipe: (_) {},
      confirmSwipe: (_) {
        onAsked();
        return confirmation.future;
      },
      child: SizedBox(height: 80, child: Text('row $id')),
    );

Future<void> _removeRowThenConfirm(
  WidgetTester tester,
  ValueNotifier<List<int>> rows,
  Completer<bool> confirmation,
  bool confirmed,
) async {
  rows.value = [2];
  await tester.pump();
  expect(find.text('row 1'), findsNothing);

  confirmation.complete(confirmed);
  await tester.pumpAndSettle();

  expect(tester.takeException(), isNull);
  expect(find.text('row 2'), findsOneWidget);
}

Future<void> _dragPastOffsetAndRelease(WidgetTester tester) async {
  final gesture = await tester.startGesture(
    tester.getCenter(find.text('row 1')),
  );
  for (var i = 0; i < 10; i++) {
    await gesture.moveBy(const Offset(60, 0));
    await tester.pump(const Duration(milliseconds: 20));
  }
  await tester.pump(const Duration(milliseconds: 500));
  await gesture.up();
  await tester.pump();
}

void main() {
  for (final confirmed in [true, false]) {
    testWidgets('removing the row while the confirmation is pending throws '
        'nothing when it then answers $confirmed', (tester) async {
      final confirmation = Completer<bool>();
      var asked = 0;
      final rows = await _pumpRows(tester, confirmation, () => asked++);

      await tester.fling(find.text('row 1'), const Offset(200, 0), 3000);
      for (var i = 0; i < 20 && asked == 0; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }

      expect(asked, 1, reason: 'the swipe asks for a confirmation');
      await _removeRowThenConfirm(tester, rows, confirmation, confirmed);
    });

    testWidgets('releasing a drag past the offset, then removing the row while '
        'the confirmation is pending, throws nothing when it answers '
        '$confirmed', (tester) async {
      final confirmation = Completer<bool>();
      var asked = 0;
      final rows = await _pumpRows(tester, confirmation, () => asked++);

      await _dragPastOffsetAndRelease(tester);

      expect(asked, 1, reason: 'the release asks for a confirmation');
      await _removeRowThenConfirm(tester, rows, confirmation, confirmed);
    });
  }
}
