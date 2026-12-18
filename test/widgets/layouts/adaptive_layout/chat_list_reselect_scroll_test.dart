import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/widgets/layouts/adaptive_layout/app_adaptive_scaffold_body.dart';
import 'package:twake_chat/widgets/layouts/enum/adaptive_destinations_enum.dart';

/// The chat list of the tabs, scrolled down by [offset].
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

void main() {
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
