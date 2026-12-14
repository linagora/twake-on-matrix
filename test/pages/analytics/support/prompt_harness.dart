import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/pages/analytics/analytics_consent_prompt.dart';

import 'consent_harness.dart';

/// Runs the prompt as the chat list does once the first sync is done.
///
/// The prompt asks once per run of the app and per account (a static set of
/// user ids), so each behaviour lives in its own spec file, one run each, and
/// a spec that asks twice uses an account of its own.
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
