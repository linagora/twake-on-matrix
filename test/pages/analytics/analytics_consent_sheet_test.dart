import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/consent_harness.dart';
import 'support/prompt_harness.dart';

void main() {
  testWidgets('an unanswered user is told the use is measured anonymously, '
      'nothing sent before a yes, and offered two buttons of equal weight', (
    tester,
  ) async {
    final harness = ConsentHarness();
    await runPromptAfterFirstSync(tester, harness);

    expect(find.textContaining('anonymously'), findsOneWidget);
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

    await expectLater(
      find.byType(BottomSheet),
      matchesGoldenFile('goldens/analytics_consent_sheet_light.png'),
    );
  });
}
