import 'package:flutter_test/flutter_test.dart';

import 'support/consent_harness.dart';
import 'support/prompt_harness.dart';

void main() {
  testWidgets('without a side service nothing is asked', (tester) async {
    final harness = ConsentHarness(hasSideService: false);
    await runPromptAfterFirstSync(tester, harness);

    expect(find.text('Allow'), findsNothing);
    expect(harness.store.writes, isEmpty);
  });
}
