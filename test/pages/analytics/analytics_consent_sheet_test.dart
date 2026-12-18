import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/consent_harness.dart';
import 'support/prompt_harness.dart';

void main() {
  testWidgets('an unanswered user is told the use is measured without the '
      'content of messages nor the name, nothing sent before a yes, that the '
      'choice can be changed, and offered two buttons of equal weight', (
    tester,
  ) async {
    final harness = ConsentHarness();
    await runPromptAfterFirstSync(tester, harness);

    expect(
      find.textContaining('without the content of your messages nor your name'),
      findsOneWidget,
    );
    expect(find.textContaining('Settings > Personalization'), findsOneWidget);
    expect(
      find.textContaining(RegExp('anonym', caseSensitive: false)),
      findsNothing,
    );
    expect(
      find.textContaining('Nothing is sent before you say yes'),
      findsOneWidget,
    );
    final allow = find.widgetWithText(OutlinedButton, 'Allow');
    final decline = find.widgetWithText(OutlinedButton, 'No thanks');
    expect(allow, findsOneWidget);
    expect(decline, findsOneWidget);
    expect(tester.getSize(allow), tester.getSize(decline));
    expect(find.byType(FilledButton), findsNothing);
    expect(harness.store.writes, isEmpty);
    expect(harness.sender.batches, isEmpty);
  });
}
