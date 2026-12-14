import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/consent_harness.dart';
import 'support/prompt_harness.dart';

/// Closed without a choice: the user still has to be asked.
Future<void> _dismiss(WidgetTester tester) async {
  tester.state<NavigatorState>(find.byType(Navigator)).pop();
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('a second account never asked is asked in the same run', (
    tester,
  ) async {
    await runPromptAfterFirstSync(
      tester,
      ConsentHarness(userId: '@first:example.com'),
    );
    expect(find.text('Allow'), findsOneWidget);
    await _dismiss(tester);

    await runPromptAfterFirstSync(
      tester,
      ConsentHarness(userId: '@second:example.com'),
    );

    expect(find.text('Allow'), findsOneWidget);
  });

  testWidgets('the same account is not asked twice in a run', (tester) async {
    await runPromptAfterFirstSync(
      tester,
      ConsentHarness(userId: '@once:example.com'),
    );
    expect(find.text('Allow'), findsOneWidget);
    await _dismiss(tester);

    await runPromptAfterFirstSync(
      tester,
      ConsentHarness(userId: '@once:example.com'),
    );

    expect(find.text('Allow'), findsNothing);
  });
}
