import 'package:flutter_test/flutter_test.dart';

import 'support/consent_harness.dart';
import 'support/prompt_harness.dart';

void main() {
  testWidgets('an Allow tapped after an account switch writes nothing for it', (
    tester,
  ) async {
    final a = ConsentHarness(userId: '@asked:example.com');
    final b = ConsentHarness(userId: '@switched:example.com');
    await runPromptAfterFirstSync(tester, a);
    expect(find.text('Allow'), findsOneWidget);
    await a.switchTo(tester, b);

    await tester.tap(find.text('Allow'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(b.store.writes, isEmpty);
    expect(b.sender.batches, isEmpty);
  });
}
