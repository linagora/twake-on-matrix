import 'package:flutter_test/flutter_test.dart';

import 'support/consent_harness.dart';
import 'support/prompt_harness.dart';

void main() {
  testWidgets('a user who already answered is not asked again', (tester) async {
    final harness = ConsentHarness(stored: consent(granted: false));
    await runPromptAfterFirstSync(tester, harness);

    expect(find.text('Allow'), findsNothing);
    expect(harness.store.writes, isEmpty);
  });
}
