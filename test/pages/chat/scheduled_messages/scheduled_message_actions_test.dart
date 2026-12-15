import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderScope;
import 'package:flutter_test/flutter_test.dart';
import 'package:pull_down_button/pull_down_button.dart';
import 'package:twake_chat/di/global/get_it_initializer.dart';
import 'package:twake_chat/domain/scheduled_message/exceptions/scheduled_message_exception.dart';
import 'package:twake_chat/pages/chat/scheduled_messages/providers/scheduled_message_actions_controller.dart';
import 'package:twake_chat/pages/chat/scheduled_messages/scheduled_messages_view.dart';
import 'package:twake_chat/pages/chat/scheduled_messages/states/scheduled_message_actions_state.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';

import '../../../domain/scheduled_message/usecases/fake_scheduled_message_source.dart';
import 'scheduled_messages_view_harness.dart';

const _labels = ['Edit', 'Change time', 'Send now', 'Cancel'];
const _generic = 'The message could not be scheduled. Try again.';
const _encrypted = 'Messages cannot be scheduled in an encrypted room.';

void main() {
  late FakeScheduledMessageSource source;

  setUp(() {
    getIt.registerSingleton(ResponsiveUtils());
    source = FakeScheduledMessageSource()
      ..messages = [scheduledMessage('a'), scheduledMessage('b')];
  });
  tearDown(() => getIt.reset());

  _menuTests(() => source);
  _oneTapTests(() => source);
  _editTests(() => source);
  _changeTimeTests(() => source);
  _editRefusalTests(() => source);
  _editWhileBusyTests(() => source);
}

Future<void> _longPress(WidgetTester tester, String text) async {
  await tester.longPress(find.text(text));
  await tester.pumpAndSettle();
}

Future<void> _pick(WidgetTester tester, String label) async {
  await tester.tap(find.widgetWithText(PullDownMenuItem, label));
  await tester.pumpAndSettle();
}

List<String> _enabled(WidgetTester tester) => [
  for (final item in tester.widgetList<PullDownMenuItem>(
    find.byType(PullDownMenuItem),
  ))
    if (item.enabled) item.title,
];

void _menuTests(FakeScheduledMessageSource Function() source) {
  testWidgets('a long press offers Edit, Change time, Send now and Cancel', (
    tester,
  ) async {
    await pumpView(tester, source());

    await _longPress(tester, 'text a');

    expect(_enabled(tester), _labels);
  });

  testWidgets('only Cancel is enabled in an encrypted room', (tester) async {
    await pumpView(
      tester,
      source(),
      setup: const ScheduledViewSetup(isEncrypted: true),
    );

    await _longPress(tester, 'text a');

    expect(_enabled(tester), ['Cancel']);
  });

  testWidgets('a tap beside the menu closes it and asks the server nothing', (
    tester,
  ) async {
    await pumpView(tester, source());
    await _longPress(tester, 'text a');
    source().calls.clear();

    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();

    expect(find.byType(PullDownMenuItem), findsNothing);
    expect(source().calls, isEmpty);
  });

  testWidgets('every action is disabled while one runs', (tester) async {
    source().actionGate = Completer<void>();
    await pumpView(tester, source());
    await _longPress(tester, 'text a');
    await _pick(tester, 'Send now');

    await _longPress(tester, 'text b');

    expect(find.byType(PullDownMenuItem), findsNWidgets(4));
    expect(_enabled(tester), isEmpty);
    source().actionGate!.complete();
    await tester.pumpAndSettle();
  });
}

void _oneTapTests(FakeScheduledMessageSource Function() source) {
  for (final (label, call) in [
    ('Send now', 'send now a'),
    ('Cancel', 'cancel a'),
  ]) {
    testWidgets('$label removes the row', (tester) async {
      await pumpView(tester, source());
      await _longPress(tester, 'text a');

      await _pick(tester, label);

      expect(source().calls, contains(call));
      expect(find.text('text a'), findsNothing);
      expect(find.text('text b'), findsOneWidget);
    });
  }

  testWidgets('a failure says so and reads the list again', (tester) async {
    source().sendNowError = const ScheduledMessageRequestFailed();
    await pumpView(tester, source());
    await _longPress(tester, 'text a');
    source().calls.clear();

    await _pick(tester, 'Send now');

    expect(source().calls, ['send now a', 'list $roomId']);
    expect(
      find.text('The action failed, the message may already be sent.'),
      findsOneWidget,
    );
    expect(find.text('text a'), findsOneWidget);
  });

  testWidgets('a Cancel the server refuses, a refused session or a timeout '
      'included, says the action failed and keeps the row', (tester) async {
    source().cancelErrors['a'] = const ScheduledMessageRequestFailed();
    await pumpView(tester, source());
    await _longPress(tester, 'text a');

    await _pick(tester, 'Cancel');

    expect(tester.takeException(), isNull);
    expect(
      find.text('The action failed, the message may already be sent.'),
      findsOneWidget,
    );
    expect(find.text('text a'), findsOneWidget);
  });

  for (final (error, text) in [
    (const ScheduledMessageRoomNotFound(), _generic),
    (const ScheduledMessageRoomEncrypted(), _encrypted),
  ]) {
    testWidgets('Send now refused with ${error.runtimeType} says "$text"', (
      tester,
    ) async {
      source().sendNowError = error;
      await pumpView(tester, source());
      await _longPress(tester, 'text a');

      await _pick(tester, 'Send now');

      expect(find.text(text), findsOneWidget);
    });
  }

  testWidgets('says when the message is already gone', (tester) async {
    source().cancelErrors['a'] = const ScheduledMessageNotFound();
    await pumpView(tester, source());
    await _longPress(tester, 'text a');

    await _pick(tester, 'Cancel');

    expect(
      find.text('This message was already sent or cancelled.'),
      findsOneWidget,
    );
  });
}

void _editTests(FakeScheduledMessageSource Function() source) {
  testWidgets('Edit opens the text and replaces the message, new one first', (
    tester,
  ) async {
    await pumpView(tester, source());
    await _longPress(tester, 'text a');
    await _pick(tester, 'Edit');
    expect(find.widgetWithText(TextField, 'text a'), findsOneWidget);
    source().calls.clear();

    await tester.enterText(find.byType(TextField), 'changed');
    await tester.pump();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(source().calls, ['again a changed', 'cancel a', 'list $roomId']);
    expect(source().rescheduledAt, [tomorrow]);
  });

  testWidgets('a failed Edit keeps the typed text and says why, then saves', (
    tester,
  ) async {
    source().scheduleError = const ScheduledMessageRequestFailed();
    await pumpView(tester, source());
    await _longPress(tester, 'text a');
    await _pick(tester, 'Edit');
    await tester.enterText(find.byType(TextField), 'changed');
    await tester.pump();

    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(find.widgetWithText(TextField, 'changed'), findsOneWidget);
    expect(
      find.text('The action failed, the message may already be sent.'),
      findsOneWidget,
    );
    source().scheduleError = null;
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsNothing);
  });

  testWidgets('Edit saved without a change asks the server nothing', (
    tester,
  ) async {
    await pumpView(tester, source());
    await _longPress(tester, 'text a');
    await _pick(tester, 'Edit');
    source().calls.clear();

    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(source().calls, isEmpty);
  });
}

void _editWhileBusyTests(FakeScheduledMessageSource Function() source) {
  testWidgets('an Edit saved while another action runs keeps the dialog and '
      'says it was not saved', (tester) async {
    await pumpView(tester, source());
    await _longPress(tester, 'text a');
    await _pick(tester, 'Edit');
    await tester.enterText(find.byType(TextField), 'changed');
    await tester.pump();
    source().actionGate = Completer<void>();
    final running =
        ProviderScope.containerOf(
              tester.element(
                find.byType(ScheduledMessagesView, skipOffstage: false),
              ),
            )
            .read(scheduledMessageActionsControllerProvider(roomId).notifier)
            .cancel(scheduledMessage('b'));
    source().calls.clear();

    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(find.widgetWithText(TextField, 'changed'), findsOneWidget);
    expect(find.text(_generic), findsOneWidget);
    expect(source().calls, isEmpty);
    source().actionGate!.complete();
    await running;
    await tester.pumpAndSettle();
  });

  for (final (label, confirm) in [
    ('Change time', true),
    ('Send now', false),
    ('Cancel', false),
  ]) {
    testWidgets('$label picked from a menu opened before another action '
        'started says it was not done', (tester) async {
      await pumpView(tester, source());
      await _longPress(tester, 'text a');
      source().actionGate = Completer<void>();
      final running = _startCancelOf(tester, 'b');
      source().calls.clear();

      await _pick(tester, label);
      if (confirm) {
        await tester.tap(find.text('OK'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('OK'));
        await tester.pumpAndSettle();
      }

      expect(find.text(_generic), findsOneWidget);
      expect(source().calls, isEmpty);
      source().actionGate!.complete();
      await running;
      await tester.pumpAndSettle();
    });
  }
}

Future<ScheduledMessageActionResult> _startCancelOf(
  WidgetTester tester,
  String id,
) =>
    ProviderScope.containerOf(
          tester.element(
            find.byType(ScheduledMessagesView, skipOffstage: false),
          ),
        )
        .read(scheduledMessageActionsControllerProvider(roomId).notifier)
        .cancel(scheduledMessage(id));

void _changeTimeTests(FakeScheduledMessageSource Function() source) {
  testWidgets('Change time replaces the message at the picked day', (
    tester,
  ) async {
    await pumpView(tester, source());
    await _longPress(tester, 'text a');
    await _pick(tester, 'Change time');
    expect(find.byType(DatePickerDialog), findsOneWidget);
    source().calls.clear();

    await tester.tap(find.text('20'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();

    expect(source().calls, ['again a null', 'cancel a', 'list $roomId']);
    expect(source().rescheduledAt, [DateTime(2026, 6, 20, 10)]);
  });

  testWidgets('Change time closed without a time asks the server nothing', (
    tester,
  ) async {
    await pumpView(tester, source());
    await _longPress(tester, 'text a');
    await _pick(tester, 'Change time');
    source().calls.clear();

    await tester.tap(find.widgetWithText(TextButton, 'Cancel'));
    await tester.pumpAndSettle();

    expect(find.byType(DatePickerDialog), findsNothing);
    expect(find.byType(SnackBar), findsNothing);
    expect(source().calls, isEmpty);
  });

  for (final (error, text) in [
    (const ScheduledMessagesUnsupported(), 'Your server does not support'),
    (const ScheduledMessageRoomNotFound(), _generic),
    (const ScheduledMessageRoomEncrypted(), _encrypted),
    (const ScheduledMessageTimeInPast(), 'Pick a time at least one minute'),
    (const ScheduledMessageDelayTooLong(), 'That is too far ahead.'),
    (
      const ScheduledMessageDelayTooLong(maxDelay: Duration(hours: 1)),
      'That time is too far away:',
    ),
    (const ScheduledMessageLimitReached(), 'You have too many scheduled'),
    (const ScheduledMessageTextTooLong(), 'This message is too long'),
  ]) {
    testWidgets('Change time refused with ${error.runtimeType} says "$text"', (
      tester,
    ) async {
      source().scheduleError = error;
      await pumpView(tester, source());
      await _longPress(tester, 'text a');
      await _pick(tester, 'Change time');

      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();

      expect(find.textContaining(text), findsOneWidget);
    });
  }
}

void _editRefusalTests(FakeScheduledMessageSource Function() source) {
  testWidgets('an Edit refused as too long says so in the dialog', (
    tester,
  ) async {
    source().scheduleError = const ScheduledMessageTextTooLong();
    await pumpView(tester, source());
    await _longPress(tester, 'text a');
    await _pick(tester, 'Edit');
    await tester.enterText(find.byType(TextField), 'changed');
    await tester.pump();

    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(find.text('This message is too long to schedule.'), findsOneWidget);
    expect(find.byType(TextField), findsOneWidget);
  });

  testWidgets('an Edit of a message whose time has passed says it is already '
      'gone, not to pick a time', (tester) async {
    source().scheduleError = const ScheduledMessageTimeInPast();
    await pumpView(tester, source());
    await _longPress(tester, 'text a');
    await _pick(tester, 'Edit');
    await tester.enterText(find.byType(TextField), 'changed');
    await tester.pump();

    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(
      find.text('This message was already sent or cancelled.'),
      findsOneWidget,
    );
    expect(find.textContaining('Pick a time'), findsNothing);
  });

  testWidgets('an Edit of a message sent while the dialog is open says it is '
      'already gone', (tester) async {
    source().cancelErrors['a'] = const ScheduledMessageNotFound();
    await pumpView(tester, source());
    await _longPress(tester, 'text a');
    await _pick(tester, 'Edit');
    await tester.enterText(find.byType(TextField), 'changed');
    await tester.pump();

    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(
      find.text('This message was already sent or cancelled.'),
      findsOneWidget,
    );
  });
}
