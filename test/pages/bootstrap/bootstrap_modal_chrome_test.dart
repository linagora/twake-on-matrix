import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/pages/bootstrap/bootstrap_modal_chrome.dart';

const _content = Key('content');

Finder get _sheet => find.byType(BootstrapModalChrome);

Future<ValueNotifier<double>> _openSheet(
  WidgetTester tester, {
  required double contentHeight,
}) async {
  tester.view.physicalSize = const Size(402, 874);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final height = ValueNotifier(contentHeight);
  addTearDown(height.dispose);
  final navigator = GlobalKey<NavigatorState>();
  await tester.pumpWidget(
    MaterialApp(navigatorKey: navigator, home: const SizedBox()),
  );
  navigator.currentState!.push(
    PageRouteBuilder<void>(
      opaque: false,
      pageBuilder: (_, _, _) => BootstrapModalChrome(
        content: ValueListenableBuilder(
          valueListenable: height,
          builder: (_, value, _) =>
              SizedBox(key: _content, width: 300, height: value),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return height;
}

Future<void> _resize(
  WidgetTester tester,
  ValueNotifier<double> height,
  double value,
) async {
  height.value = value;
  await tester.pumpAndSettle();
}

Future<void> _dragDown(WidgetTester tester, double distance) async {
  await tester.timedDrag(
    find.byKey(_content),
    Offset(0, distance),
    const Duration(seconds: 1),
  );
  await tester.pumpAndSettle();
}

Future<void> _expectBroughtBack(WidgetTester tester, double distance) async {
  final before = tester.getTopLeft(find.byKey(_content));

  await _dragDown(tester, distance);

  expect(_sheet, findsOneWidget);
  expect(tester.getTopLeft(find.byKey(_content)), before);
}

void main() {
  group('the mobile bootstrap sheet', () {
    testWidgets('closes when dragged down past the threshold', (tester) async {
      await _openSheet(tester, contentHeight: 400);

      await _dragDown(tester, 200);

      expect(_sheet, findsNothing);
    });

    testWidgets('comes back after a short drag', (tester) async {
      await _openSheet(tester, contentHeight: 400);

      await _expectBroughtBack(tester, 60);
    });

    testWidgets('measures its threshold on the content once it has grown', (
      tester,
    ) async {
      final height = await _openSheet(tester, contentHeight: 100);
      await _resize(tester, height, 500);

      await _expectBroughtBack(tester, 100);
    });

    testWidgets('measures its threshold on the content once it has shrunk', (
      tester,
    ) async {
      final height = await _openSheet(tester, contentHeight: 500);
      await _resize(tester, height, 100);

      await _dragDown(tester, 70);

      expect(_sheet, findsNothing);
    });
  });
}
