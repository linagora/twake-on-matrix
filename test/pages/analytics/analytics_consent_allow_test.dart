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
      expect(
        harness.snapshots,
        hasLength(1),
        reason: 'the answer and the prompt tell the week once',
      );
      expect(harness.snapshots.single['searchStyle'], 'collapsing');
      expect(harness.device.snapshotWeek, '2026-W50');
    },
  );
}
