import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/pages/analytics/analytics_consent_prompt.dart';

import 'consent_harness.dart';

Future<void> runPromptAfterFirstSync(
  WidgetTester tester,
  ConsentHarness harness,
) async {
  await harness.pump(
    tester,
    Builder(
      builder: (context) => Scaffold(
        body: TextButton(
          onPressed: () => AnalyticsConsentPrompt.afterFirstSync(context),
          child: const Text('first sync done'),
        ),
      ),
    ),
  );
  await tester.tap(find.text('first sync done'));
  await tester.pumpAndSettle();
}
