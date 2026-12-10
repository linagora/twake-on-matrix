import 'package:flutter_test/flutter_test.dart';

import 'support/consent_harness.dart';
import 'support/prompt_harness.dart';

void main() {
  testWidgets('dismissing the sheet without a choice writes nothing', (
    tester,
  ) async {
    final harness = ConsentHarness();
    await runPromptAfterFirstSync(tester, harness);

    await tester.tapAt(const Offset(195, 20)); // the barrier above the sheet
    await tester.pumpAndSettle();

    expect(find.text('Allow'), findsNothing);
    expect(harness.store.writes, isEmpty);
    expect(harness.sender.batches, isEmpty);
  });
}
