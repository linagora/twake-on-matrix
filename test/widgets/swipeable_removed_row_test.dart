// Sentry R0: a row removed from the list while its swipe confirmation is
// pending must not throw when the confirmation ends.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/widgets/swipeable.dart';

void main() {
  testWidgets('removing the row while the confirmation is pending throws '
      'nothing', (tester) async {
    final confirmation = Completer<bool>();
    var asked = 0;
    final rows = ValueNotifier<List<int>>([1, 2]);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ValueListenableBuilder<List<int>>(
            valueListenable: rows,
            builder: (context, ids, _) => ListView(
              children: [
                for (final id in ids)
                  Swipeable(
                    key: ValueKey(id),
                    onSwipe: (_) {},
                    confirmSwipe: (_) {
                      asked++;
                      return confirmation.future;
                    },
                    child: SizedBox(height: 80, child: Text('row $id')),
                  ),
              ],
            ),
          ),
        ),
      ),
    );

    await tester.fling(find.text('row 1'), const Offset(200, 0), 3000);
    for (var i = 0; i < 20 && asked == 0; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }

    expect(asked, 1, reason: 'the swipe asks for a confirmation');
    rows.value = [2];
    await tester.pump();
    expect(find.text('row 1'), findsNothing);

    confirmation.complete(true);
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('row 2'), findsOneWidget);
  });

  testWidgets('releasing a drag past the offset, then removing the row while '
      'the confirmation is pending, throws nothing', (tester) async {
    final confirmation = Completer<bool>();
    var asked = 0;
    final rows = ValueNotifier<List<int>>([1, 2]);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ValueListenableBuilder<List<int>>(
            valueListenable: rows,
            builder: (context, ids, _) => ListView(
              children: [
                for (final id in ids)
                  Swipeable(
                    key: ValueKey(id),
                    onSwipe: (_) {},
                    confirmSwipe: (_) {
                      asked++;
                      return confirmation.future;
                    },
                    child: SizedBox(height: 80, child: Text('row $id')),
                  ),
              ],
            ),
          ),
        ),
      ),
    );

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

    expect(asked, 1, reason: 'the release asks for a confirmation');
    rows.value = [2];
    await tester.pump();
    expect(find.text('row 1'), findsNothing);

    confirmation.complete(true);
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('row 2'), findsOneWidget);
  });
}
