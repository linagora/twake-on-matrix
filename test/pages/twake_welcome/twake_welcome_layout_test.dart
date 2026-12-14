import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/pages/twake_welcome/widgets/twake_welcome_layout.dart';

const _header = Key('header');
const _actions = Key('actions');

Future<({Rect header, Rect actions})> _layout(
  WidgetTester tester,
  double height, {
  double topInset = 0,
}) async {
  tester.view
    ..devicePixelRatio = 1
    ..physicalSize = Size(960, height);
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(padding: EdgeInsets.only(top: topInset)),
        child: const TwakeWelcomeLayout(
          header: SizedBox(key: _header, width: 300, height: 200),
          actions: SizedBox(key: _actions, width: 400, height: 300),
        ),
      ),
    ),
  );
  return (
    header: tester.getRect(find.byKey(_header)),
    actions: tester.getRect(find.byKey(_actions)),
  );
}

void main() {
  testWidgets('centers the header on a tall screen', (tester) async {
    final rects = await _layout(tester, 1000);

    expect(rects.header.center, const Offset(480, 500));
    expect(rects.actions.bottom, 1000);
  });

  testWidgets('moves the header up before it meets the actions', (
    tester,
  ) async {
    final rects = await _layout(tester, 600);

    expect(rects.header.size, const Size(300, 200));
    expect(rects.header.bottom, 300 - TwakeWelcomeLayout.minGap);
  });

  testWidgets('shrinks the header when it cannot move further up', (
    tester,
  ) async {
    final rects = await _layout(tester, 470, topInset: 46);

    expect(rects.header.height, closeTo(100, 0.01));
    expect(rects.header.top, closeTo(46, 0.01));
    expect(rects.header.bottom, lessThan(rects.actions.top));
  });
}
