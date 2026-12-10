import 'package:flutter_test/flutter_test.dart';

import 'support/consent_harness.dart';
import 'support/prompt_harness.dart';

void main() {
  testWidgets(
    'one tap on No thanks writes a refused consent and closes the sheet',
    (tester) async {
      final harness = ConsentHarness();
      await runPromptAfterFirstSync(tester, harness);

      await tester.tap(find.text('No thanks'));
      await tester.pumpAndSettle();

      expect(harness.store.writes.map((c) => c.granted), [false]);
      expect(find.text('No thanks'), findsNothing);
    },
  );
}
