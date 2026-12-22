import 'package:flutter_test/flutter_test.dart';

import 'support/consent_harness.dart';
import 'support/prompt_harness.dart';

void main() {
  testWidgets('a user who allowed it tells the settings once this week, '
      'with the stored choices and not the defaults', (tester) async {
    final harness = ConsentHarness(stored: consent(granted: true));
    await runPromptAfterFirstSync(tester, harness);
    await harness.service.flush();

    expect(find.text('Allow'), findsNothing);
    expect(harness.snapshots, hasLength(1));
    expect(harness.snapshots.single['searchStyle'], 'collapsing');
    expect(harness.snapshots.single['language'], 'en');
    expect(harness.device.snapshotWeek, '2026-W50');
  });
}
