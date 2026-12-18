import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/pages/chat/chat_floating_button_badge.dart';

import '../../utils/accessible_name.dart';

// The jump-to-latest button of the chat: a mini FAB named by its tooltip, the
// way the screen builds it, with the unread count badge floating above it.
Future<void> _pump(WidgetTester tester, {required int count}) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: Center(
          child: ChatFloatingButtonBadge(
            count: count,
            child: FloatingActionButton(
              onPressed: () {},
              mini: true,
              tooltip: 'Jump to latest messages',
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              child: const Icon(Icons.arrow_downward_outlined),
            ),
          ),
        ),
      ),
    ),
  );
}

void main() {
  testWidgets('without unread messages, the button is just named', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await _pump(tester, count: 0);

    final jump = byAccessibleName('Jump to latest messages');
    expect(jump, findsOneWidget);
    expect(isActivatableButton(jump.evaluate().single), isTrue);
    handle.dispose();
  });

  testWidgets('with unread messages, the count is spoken in the same node as '
      'the name', (tester) async {
    final handle = tester.ensureSemantics();
    await _pump(tester, count: 3);

    final jump = byAccessibleName(RegExp('Jump to latest messages'));
    expect(jump, findsOneWidget);
    final node = jump.evaluate().single;
    expect(accessibleName(node), contains('3'));
    expect(isActivatableButton(node), isTrue);
    handle.dispose();
  });

  testWidgets('the unread count is not a second node to swipe through', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await _pump(tester, count: 3);

    expect(byAccessibleName(RegExp(r'^3$')), findsNothing);
    handle.dispose();
  });

  testWidgets('the name carries no count when there is none', (tester) async {
    final handle = tester.ensureSemantics();
    await _pump(tester, count: 0);

    final node = byAccessibleName(RegExp('Jump to latest')).evaluate().single;
    expect(accessibleName(node), isNot(contains('0')));
    handle.dispose();
  });

  testWidgets('the jump button passes the labeled tap target guideline', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await _pump(tester, count: 3);

    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    handle.dispose();
  });
}
