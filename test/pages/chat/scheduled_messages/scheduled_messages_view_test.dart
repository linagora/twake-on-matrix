import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/di/global/get_it_initializer.dart';
import 'package:twake_chat/domain/scheduled_message/exceptions/scheduled_message_exception.dart';
import 'package:twake_chat/pages/chat/scheduled_messages/providers/scheduled_message_actions_controller.dart';
import 'package:twake_chat/pages/chat/scheduled_messages/scheduled_messages_view.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';
import 'package:twake_chat/widgets/app_bars/twake_app_bar.dart';
import 'package:twake_chat/widgets/twake_components/twake_loading/center_loading_indicator.dart';
import 'package:twake_chat/widgets/twake_components/twake_loading/twake_progress_indicator.dart';
import 'package:twake_chat/widgets/twake_components/twake_text_button.dart';

import '../../../domain/scheduled_message/usecases/fake_scheduled_message_source.dart';
import 'scheduled_messages_view_harness.dart';

final _largeLoader = find.byWidgetPredicate(
  (widget) =>
      widget is CenterLoadingIndicator &&
      widget.size == TwakeProgressIndicatorSize.large,
);

void main() {
  late FakeScheduledMessageSource source;

  setUp(() {
    getIt.registerSingleton(ResponsiveUtils());
    source = FakeScheduledMessageSource();
  });
  tearDown(() => getIt.reset());

  testWidgets('shows its title in the Twake app bar', (tester) async {
    await pumpView(tester, source);

    expect(
      find.widgetWithText(TwakeAppBar, 'Scheduled messages'),
      findsOneWidget,
    );
  });

  testWidgets('does not hold the actions controller while no action runs', (
    tester,
  ) async {
    await pumpView(tester, source);

    final container = ProviderScope.containerOf(
      tester.element(find.byType(ScheduledMessagesView)),
    );
    expect(
      container.exists(scheduledMessageActionsControllerProvider(roomId)),
      isFalse,
    );
  });

  testWidgets('shows that it is loading', (tester) async {
    source.listGate = Completer<void>();
    await pumpView(tester, source, settle: false);

    expect(_largeLoader, findsOneWidget);
    source.listGate!.complete();
    await tester.pumpAndSettle();
  });

  testWidgets('offers Retry after a failure, which reads the list again', (
    tester,
  ) async {
    source.listError = const ScheduledMessageRequestFailed();
    await pumpView(tester, source);
    expect(find.text('Scheduled messages could not be loaded'), findsOneWidget);
    source
      ..listError = null
      ..messages = [scheduledMessage('a')];

    await tester.tap(find.widgetWithText(TwakeTextButton, 'Retry'));
    await tester.pumpAndSettle();

    expect(find.text('text a'), findsOneWidget);
    expect(source.calls, ['list $roomId', 'list $roomId']);
  });

  testWidgets('shows that it is loading again after Retry, not the failure', (
    tester,
  ) async {
    source.listError = const ScheduledMessageRequestFailed();
    await pumpView(tester, source);
    source
      ..listError = null
      ..listGate = Completer<void>()
      ..messages = [scheduledMessage('a')];

    await tester.tap(find.text('Retry'));
    await tester.pump();

    expect(_largeLoader, findsOneWidget);
    expect(find.text('Scheduled messages could not be loaded'), findsNothing);
    source.listGate!.complete();
    await tester.pumpAndSettle();
    expect(find.text('text a'), findsOneWidget);
  });

  testWidgets('goes back to the chat from the app bar', (tester) async {
    await pumpView(tester, source);

    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();

    expect(find.byType(ScheduledMessagesView), findsNothing);
  });

  testWidgets('says when no message is scheduled', (tester) async {
    await pumpView(tester, source);

    expect(find.text('No scheduled message'), findsOneWidget);
  });

  testWidgets('groups the messages under the day they go, with their time', (
    tester,
  ) async {
    source.messages = [
      scheduledMessage('d', sendAt: now.add(const Duration(hours: 6))),
      scheduledMessage('a'),
      scheduledMessage('b', sendAt: tomorrow.add(const Duration(minutes: 2))),
      scheduledMessage('c', sendAt: DateTime(2027, 1, 2, 9, 5)),
    ];
    await pumpView(tester, source);

    final rows = [
      for (final text in [
        'Today',
        'text d',
        'June 16',
        'text a',
        'text b',
        'January 2, 2027',
        'text c',
      ])
        tester.getTopLeft(find.text(text)).dy,
    ];
    expect(rows, orderedEquals([...rows]..sort()));
    expect(find.text('10:00'), findsOneWidget);
    expect(find.text('10:02'), findsOneWidget);
    expect(find.text('09:05'), findsOneWidget);
    expect(find.textContaining(', 2027'), findsOneWidget);
  });

  testWidgets('warns in an encrypted room', (tester) async {
    source.messages = [scheduledMessage('a')];
    await pumpView(
      tester,
      source,
      setup: const ScheduledViewSetup(isEncrypted: true),
    );

    expect(find.textContaining('would be sent unencrypted'), findsOneWidget);
  });

  testWidgets('does not warn in an unencrypted room', (tester) async {
    source.messages = [scheduledMessage('a')];
    await pumpView(tester, source);

    expect(find.text('text a'), findsOneWidget);
    expect(find.textContaining('would be sent unencrypted'), findsNothing);
  });
}
