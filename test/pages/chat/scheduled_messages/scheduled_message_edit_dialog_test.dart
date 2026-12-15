import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/chat/scheduled_messages/widgets/scheduled_message_edit_dialog.dart';

void main() {
  testWidgets('the dialog removed while Save runs ignores the late answer', (
    tester,
  ) async {
    final answer = Completer<String?>();
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: L10n.localizationsDelegates,
        supportedLocales: L10n.supportedLocales,
        home: Scaffold(
          body: ScheduledMessageEditDialog(
            initialText: 'later',
            onSave: (_) => answer.future,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Save'));
    await tester.pump();
    await tester.pumpWidget(const SizedBox());
    answer.complete('failed');
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
  });

  testWidgets('Save that throws surfaces the error and unlocks the dialog', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: L10n.localizationsDelegates,
        supportedLocales: L10n.supportedLocales,
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => showDialog<void>(
              context: context,
              builder: (_) => ScheduledMessageEditDialog(
                initialText: 'later',
                onSave: (_) async => throw StateError('boom'),
              ),
            ),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    final errors = <Object>[];
    await runZonedGuarded(
      () => tester.tap(find.text('Save')),
      (error, _) => errors.add(error),
    );
    await tester.pumpAndSettle();

    expect(errors, [isA<StateError>()]);
    TextButton button(String label) =>
        tester.widget<TextButton>(find.widgetWithText(TextButton, label));
    expect(button('Save').onPressed, isNotNull);
    expect(button('Cancel').onPressed, isNotNull);

    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.byType(ScheduledMessageEditDialog), findsNothing);
  });
}
