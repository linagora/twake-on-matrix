import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderScope;
import 'package:flutter_test/flutter_test.dart';
import 'package:pull_down_button/pull_down_button.dart';
import 'package:twake_chat/data/scheduled_message/datasources_impl/scheduled_message_source.provider.dart';
import 'package:twake_chat/di/global/get_it_initializer.dart';
import 'package:twake_chat/pages/chat/scheduled_messages/scheduled_messages_view.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';

import '../../../domain/scheduled_message/usecases/fake_scheduled_message_source.dart';
import 'scheduled_messages_view_harness.dart';

void main() {
  late FakeScheduledMessageSource source;
  late bool isActive;

  setUp(() {
    getIt.registerSingleton(ResponsiveUtils());
    isActive = true;
    source = FakeScheduledMessageSource()..messages = [scheduledMessage('a')];
  });
  tearDown(() => getIt.reset());

  Future<void> openMenu(WidgetTester tester) async {
    await pumpView(
      tester,
      source,
      setup: ScheduledViewSetup(isActiveAccount: () => isActive),
    );
    await tester.longPress(find.text('text a'));
    await tester.pumpAndSettle();
    source.calls.clear();
  }

  Future<void> pick(WidgetTester tester, String label) async {
    await tester.tap(find.widgetWithText(PullDownMenuItem, label));
    await tester.pumpAndSettle();
  }

  Future<void> tapOk(WidgetTester tester) async {
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
  }

  for (final label in ['Send now', 'Cancel']) {
    testWidgets('$label picked after an account switch does nothing', (
      tester,
    ) async {
      await openMenu(tester);
      isActive = false;

      await pick(tester, label);

      expect(source.calls, isEmpty);
      expect(find.text('text a'), findsOneWidget);
    });
  }

  testWidgets('hides the list once another account is active', (tester) async {
    final other = FakeScheduledMessageSource()
      ..messages = [scheduledMessage('b')];
    await pumpView(
      tester,
      source,
      setup: ScheduledViewSetup(
        isActiveAccount: () => isActive,
        otherAccountSource: other,
      ),
    );
    expect(find.text('text a'), findsOneWidget);

    isActive = false;
    ProviderScope.containerOf(
      tester.element(find.byType(ScheduledMessagesView)),
    ).invalidate(scheduledMessageSourceProvider);
    await tester.pumpAndSettle();

    expect(find.text('text a'), findsNothing);
    expect(find.text('text b'), findsNothing);
  });

  testWidgets('an Edit saved after an account switch replaces nothing and '
      'keeps the typed text', (tester) async {
    await openMenu(tester);
    await pick(tester, 'Edit');
    await tester.enterText(find.byType(TextField), 'changed');
    await tester.pump();
    isActive = false;

    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(source.calls, isEmpty);
    expect(source.rescheduledAt, isEmpty);
    expect(find.widgetWithText(TextField, 'changed'), findsOneWidget);
    expect(
      find.text('The message could not be scheduled. Try again.'),
      findsOneWidget,
    );
  });

  testWidgets('a time picked after an account switch replaces nothing', (
    tester,
  ) async {
    await openMenu(tester);
    await pick(tester, 'Change time');
    await tapOk(tester);
    isActive = false;

    await tapOk(tester);

    expect(source.calls, isEmpty);
  });

  testWidgets('Cancel after a forced logout does nothing and throws nothing', (
    tester,
  ) async {
    await openMenu(tester);
    isActive = false;
    ProviderScope.containerOf(
      tester.element(find.byType(ScheduledMessagesView)),
    ).invalidate(scheduledMessageSourceProvider);

    await pick(tester, 'Cancel');

    expect(tester.takeException(), isNull);
    expect(source.calls, isEmpty);
  });
}
