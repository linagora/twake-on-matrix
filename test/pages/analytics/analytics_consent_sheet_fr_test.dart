import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/consent_harness.dart';
import 'support/prompt_harness.dart';

void main() {
  testWidgets('in French the sheet speaks French', (tester) async {
    await runPromptAfterFirstSync(
      tester,
      ConsentHarness(locale: const Locale('fr')),
    );

    expect(find.textContaining('de façon anonyme'), findsOneWidget);
    expect(find.text('Autoriser'), findsOneWidget);
    expect(find.text('Non merci'), findsOneWidget);
  });
}
