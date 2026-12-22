import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/widgets/layouts/adaptive_layout/app_adaptive_scaffold_body.dart';
import 'package:twake_chat/widgets/layouts/enum/adaptive_destinations_enum.dart';

import '../../../pages/chat_list/chat_list_header_test_harness.dart';

Future<ScrollController> _pumpScrolledList(
  WidgetTester tester,
  AppAdaptiveScaffoldBodyController tabs, {
  double offset = 2000,
}) async {
  final scroll = tabs.chatListScrollController;
  await tester.pumpWidget(
    MaterialApp(
      home: ListView.builder(
        controller: scroll,
        itemCount: 200,
        itemBuilder: (_, index) => SizedBox(height: 60, child: Text('$index')),
      ),
    ),
  );
  scroll.jumpTo(offset);
  await tester.pump();
  return scroll;
}

Future<AppAdaptiveScaffoldBodyController> _pumpScrolledTabs(
  WidgetTester tester,
) async {
  await HeaderHarness.pump(
    tester,
    const HeaderView.phone(),
    buildView: (controller) {
      controller.matrixState.waitForFirstSync = true;
      return const AppAdaptiveScaffoldBody(args: null);
    },
  );
  await scrollDown(tester, 400);
  final tabs = tester.state<AppAdaptiveScaffoldBodyController>(
    find.byType(AppAdaptiveScaffoldBody),
  );
  expect(tabs.chatListScrollController.offset, greaterThan(0));
  return tabs;
}

void main() {
  setUpHeaderTests();

  testWidgets('on the mounted tabs, only a tap on the active tab scrolls the '
      'chat list to the top', (tester) async {
    final tabs = await _pumpScrolledTabs(tester);
    final scroll = tabs.chatListScrollController;
    final offset = scroll.offset;
    final chats = tabs.destinations.indexOf(AdaptiveDestinationEnum.rooms);
    final activity = tabs.destinations.indexOf(
      AdaptiveDestinationEnum.activity,
    );

    tabs.onDestinationSelected(activity);
    await tester.pumpAndSettle();
    tabs.onDestinationSelected(chats);
    await tester.pumpAndSettle();
    expect(scroll.offset, offset);

    tabs.onDestinationSelected(chats);
    await tester.pumpAndSettle();
    expect(scroll.offset, 0);
  });

  testWidgets('tapping Chats again scrolls the chat list back to the top', (
    tester,
  ) async {
    final tabs = AppAdaptiveScaffoldBodyController();
    final scroll = await _pumpScrolledList(tester, tabs);

    tabs.onDestinationReselected(AdaptiveDestinationEnum.rooms);
    await tester.pumpAndSettle();

    expect(scroll.offset, 0);
  });

  testWidgets('tapping another tab again leaves the chat list where it is', (
    tester,
  ) async {
    final tabs = AppAdaptiveScaffoldBodyController();
    final scroll = await _pumpScrolledList(tester, tabs);

    tabs.onDestinationReselected(AdaptiveDestinationEnum.contacts);
    await tester.pumpAndSettle();

    expect(scroll.offset, 2000);
  });

  test('tapping Chats again before the list is built does nothing', () {
    AppAdaptiveScaffoldBodyController().onDestinationReselected(
      AdaptiveDestinationEnum.rooms,
    );
  });
}
