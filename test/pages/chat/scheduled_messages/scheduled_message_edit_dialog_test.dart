import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:linagora_design_flutter/dialog/confirmation_dialog_builder.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/chat/scheduled_messages/widgets/scheduled_message_edit_dialog.dart';

Future<void> _pumpApp(WidgetTester tester, Widget home) => tester.pumpWidget(
  MaterialApp(
    localizationsDelegates: L10n.localizationsDelegates,
    supportedLocales: L10n.supportedLocales,
    home: home,
  ),
);

void _blankTextTests() {
  for (final blank in ['', '   ']) {
    testWidgets('Save is off and asks nothing while the text is "$blank"', (
      tester,
    ) async {
      final saved = <String>[];
      await _pumpApp(
        tester,
        Scaffold(
          body: ScheduledMessageEditDialog(
            initialText: 'later',
            onSave: (text) async {
              saved.add(text);
              return null;
            },
          ),
        ),
      );
      await tester.enterText(find.byType(TextField), blank);
      await tester.pump();

      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      expect(
        tester
            .widget<TextButton>(find.widgetWithText(TextButton, 'Save'))
            .onPressed,
        isNull,
      );
      expect(saved, isEmpty);
    });
  }
}

void _lateAnswerTests() {
  testWidgets('the dialog removed while Save runs ignores the late answer', (
    tester,
  ) async {
    final answer = Completer<String?>();
    await _pumpApp(
      tester,
      Scaffold(
        body: ScheduledMessageEditDialog(
          initialText: 'later',
          onSave: (_) => answer.future,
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
}

void _typingWhileSavingTests() {
  testWidgets('the text cannot change while Save runs', (tester) async {
    final answer = Completer<String?>();
    await _pumpApp(
      tester,
      Scaffold(
        body: ScheduledMessageEditDialog(
          initialText: 'later',
          onSave: (_) => answer.future,
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Save'));
    await tester.pump();

    expect(tester.widget<TextField>(find.byType(TextField)).readOnly, isTrue);
    answer.complete('failed');
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(find.byType(TextField)).readOnly, isFalse);
  });
}

void _throwingSaveTests() {
  testWidgets('Save that throws surfaces the error and unlocks the dialog', (
    tester,
  ) async {
    await _pumpApp(
      tester,
      Builder(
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

void _frameTests() {
  testWidgets('is the design system confirmation dialog with Edit as title', (
    tester,
  ) async {
    await _pumpApp(
      tester,
      Scaffold(
        body: ScheduledMessageEditDialog(
          initialText: 'later',
          onSave: (_) async => null,
        ),
      ),
    );

    expect(find.byType(ConfirmationDialogBuilder), findsOneWidget);
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.text('Edit'), findsOneWidget);
  });

  testWidgets('keeps the lines of a long text and shows at most 8 of them', (
    tester,
  ) async {
    final saved = <String>[];
    final lines = List.generate(12, (i) => 'line $i').join('\n');
    await _pumpApp(
      tester,
      Scaffold(
        body: ScheduledMessageEditDialog(
          initialText: lines,
          onSave: (text) async {
            saved.add(text);
            return null;
          },
        ),
      ),
    );

    expect(tester.widget<TextField>(find.byType(TextField)).maxLines, 8);
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(saved, [lines]);
  });
}

void main() {
  _frameTests();
  _blankTextTests();
  _lateAnswerTests();
  _typingWhileSavingTests();
  _throwingSaveTests();
}
