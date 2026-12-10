import 'package:flutter_test/flutter_test.dart';

import 'support/consent_harness.dart';
import 'support/prompt_harness.dart';

void main() {
  testWidgets(
    'one tap on Allow writes a granted consent and closes the sheet',
    (tester) async {
      final harness = ConsentHarness();
      await runPromptAfterFirstSync(tester, harness);

      await tester.tap(find.text('Allow'));
      await tester.pumpAndSettle();

      expect(harness.store.writes.map((c) => c.granted), [true]);
      expect(find.text('Allow'), findsNothing);
      await harness.service.flush(); // a yes queues an event and its timer
    },
  );
}
