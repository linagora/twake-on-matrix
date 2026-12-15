import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pull_down_button/pull_down_button.dart';
import 'package:twake_chat/di/global/get_it_initializer.dart';
import 'package:twake_chat/domain/scheduled_message/exceptions/scheduled_message_exception.dart';
import 'package:twake_chat/pages/chat/scheduled_messages/scheduled_messages_view.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';

import '../../../domain/scheduled_message/usecases/fake_scheduled_message_source.dart';
import 'scheduled_messages_view_harness.dart';

void main() {
  late FakeScheduledMessageSource source;

  setUp(() {
    getIt.registerSingleton(ResponsiveUtils());
    source = FakeScheduledMessageSource()..messages = [scheduledMessage('a')];
  });
  tearDown(() => getIt.reset());

  Future<void> pick(WidgetTester tester, String label) async {
    source.actionGate = Completer<void>();
    await pumpView(tester, source);
    await tester.longPress(find.text('text a'));
    await tester.pumpAndSettle();
    source.calls.clear();
    await tester.tap(find.widgetWithText(PullDownMenuItem, label));
    await tester.pumpAndSettle();
  }

  Future<void> leaveTheList(WidgetTester tester) async {
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    expect(find.byType(ScheduledMessagesView), findsNothing);
  }

  testWidgets('leaving the list while Send now runs still ends it and reads '
      'no list', (tester) async {
    await pick(tester, 'Send now');

    await leaveTheList(tester);
    source.actionGate!.complete();
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(source.calls, ['send now a']);
  });

  testWidgets('leaving the list while Cancel fails shows nothing and reads '
      'no list', (tester) async {
    source.cancelErrors['a'] = const ScheduledMessageRequestFailed();
    await pick(tester, 'Cancel');

    await leaveTheList(tester);
    source.actionGate!.complete();
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.byType(SnackBar), findsNothing);
    expect(source.calls, ['cancel a']);
  });

  Future<void> removeTheListUnder(WidgetTester tester) async {
    final list = tester.element(find.byType(ScheduledMessagesView));
    Navigator.of(list).removeRoute(ModalRoute.of(list)!);
    await tester.pump();
    expect(find.byType(ScheduledMessagesView), findsNothing);
  }

  testWidgets('leaving the list while the menu is open runs no action', (
    tester,
  ) async {
    await pumpView(tester, source);
    await tester.longPress(find.text('text a'));
    await tester.pumpAndSettle();
    source.calls.clear();

    await removeTheListUnder(tester);
    await tester.tap(find.widgetWithText(PullDownMenuItem, 'Cancel'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(source.calls, isEmpty);
  });

  testWidgets('leaving the list while the time picker is open reschedules '
      'nothing', (tester) async {
    await pumpView(tester, source);
    await tester.longPress(find.text('text a'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(PullDownMenuItem, 'Change time'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    source.calls.clear();

    await removeTheListUnder(tester);
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(source.calls, isEmpty);
  });

  testWidgets('an Edit saved after the list is gone says it was not saved and '
      'asks the server nothing', (tester) async {
    await pumpView(tester, source);
    await tester.longPress(find.text('text a'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(PullDownMenuItem, 'Edit'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'changed');
    await tester.pump();
    source.calls.clear();

    await removeTheListUnder(tester);
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(
      find.text('The message could not be scheduled. Try again.'),
      findsOneWidget,
    );
    expect(source.calls, isEmpty);
  });

  Future<void> saveEdit(WidgetTester tester) async {
    await pick(tester, 'Edit');
    await tester.enterText(find.byType(TextField), 'changed');
    await tester.pump();
    await tester.tap(find.text('Save'));
    await tester.pump();
  }

  testWidgets('a double tap on Save replaces the message once', (tester) async {
    await pick(tester, 'Edit');
    await tester.enterText(find.byType(TextField), 'changed');
    await tester.pump();

    await tester.tap(find.text('Save'));
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(find.byType(TextField), findsOneWidget);
    source.actionGate!.complete();
    await tester.pumpAndSettle();
    expect(source.calls, ['again a changed', 'cancel a', 'list $roomId']);
    expect(find.byType(TextField), findsNothing);
  });

  testWidgets('the barrier, Back and Cancel keep the dialog while it saves', (
    tester,
  ) async {
    await saveEdit(tester);

    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'Cancel'));
    await tester.pumpAndSettle();

    expect(find.byType(TextField), findsOneWidget);
    source.actionGate!.complete();
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsNothing);
    expect(source.calls, ['again a changed', 'cancel a', 'list $roomId']);
  });
}
