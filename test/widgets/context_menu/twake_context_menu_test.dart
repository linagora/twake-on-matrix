import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/utils/platform_infos.dart';
import 'package:twake_chat/widgets/context_menu/context_menu_action.dart';
import 'package:twake_chat/widgets/context_menu/twake_context_menu.dart';

import '../../support/below_call_band.dart';

const _phone = Size(390, 844);

const _folderActions = [
  ContextMenuAction(name: 'Edit folder', icon: Icons.edit_outlined),
  ContextMenuAction(name: 'Delete folder', icon: Icons.delete_outline),
];

const _longAction = [
  ContextMenuAction(
    name: 'An action with a label long enough to reach the max width',
    icon: Icons.edit_outlined,
  ),
];

Future<Rect> _openMenuAt(
  WidgetTester tester,
  Offset position, {
  Size screen = _phone,
  double leftInset = 0,
  List<ContextMenuAction> actions = _folderActions,
  bool respectLeftPosition = false,
  double topInset = 0,
  double bottomInset = 0,
  double bandHeight = 0,
}) async {
  PlatformInfos.isTestingForIOS = true;
  addTearDown(() => PlatformInfos.isTestingForIOS = false);
  tester.view.physicalSize = screen;
  tester.view.devicePixelRatio = 1;
  tester.view.padding = FakeViewPadding(
    left: leftInset,
    top: topInset,
    bottom: bottomInset,
  );
  tester.view.viewPadding = FakeViewPadding(
    left: leftInset,
    top: topInset,
    bottom: bottomInset,
  );
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    MaterialApp(
      builder: bandHeight == 0
          ? null
          : (context, child) => belowCallBand(bandHeight, context, child),
      home: Builder(
        builder: (context) => Center(
          child: TextButton(
            onPressed: () => showDialog(
              context: context,
              builder: (dialogContext) => TwakeContextMenu(
                dialogContext: dialogContext,
                position: position,
                listActions: actions,
                respectLeftPosition: respectLeftPosition,
              ),
            ),
            child: const Text('open'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
  return tester.getRect(find.byType(Card));
}

void main() {
  group('TwakeContextMenu horizontal position', () {
    for (final tapX in [8.0, 40.0, 150.0, 195.0, 300.0, 350.0, 382.0]) {
      testWidgets('stays on screen for a tap at x=$tapX', (tester) async {
        final rect = await _openMenuAt(tester, Offset(tapX, 200));

        expect(rect.left, greaterThanOrEqualTo(8));
        expect(rect.right, lessThanOrEqualTo(_phone.width - 8));
      });
    }

    testWidgets('opens to the right of a tap that leaves enough room', (
      tester,
    ) async {
      final rect = await _openMenuAt(tester, const Offset(40, 200));

      expect(rect.left, 40);
    });

    testWidgets('opens to the left of a tap near the right edge', (
      tester,
    ) async {
      final rect = await _openMenuAt(tester, const Offset(350, 200));

      expect(rect.right, 350);
    });

    testWidgets('anchors a narrow menu at the tap when it fits', (
      tester,
    ) async {
      final rect = await _openMenuAt(
        tester,
        const Offset(230, 200),
        actions: const [ContextMenuAction(name: 'Edit')],
      );

      expect(rect.right, 230);
    });

    testWidgets('opens a narrow menu to the right of the tap when it fits', (
      tester,
    ) async {
      final rect = await _openMenuAt(
        tester,
        const Offset(100, 200),
        actions: const [ContextMenuAction(name: 'Edit')],
      );

      expect(rect.left, 100);
    });

    testWidgets('keeps a left-anchored menu at the tap when it fits', (
      tester,
    ) async {
      final rect = await _openMenuAt(
        tester,
        const Offset(40, 200),
        respectLeftPosition: true,
      );

      expect(rect.left, 40);
    });

    testWidgets('keeps a left-anchored menu inside the right edge', (
      tester,
    ) async {
      final rect = await _openMenuAt(
        tester,
        const Offset(350, 200),
        respectLeftPosition: true,
      );

      expect(rect.right, lessThanOrEqualTo(_phone.width - 8));
    });

    testWidgets('stays inside the safe area in landscape', (tester) async {
      final rect = await _openMenuAt(
        tester,
        const Offset(490, 200),
        screen: const Size(800, 390),
        leftInset: 44,
        actions: _longAction,
      );

      expect(rect.left, greaterThanOrEqualTo(44 + 8));
      expect(rect.right, lessThanOrEqualTo(800 - 8));
    });

    testWidgets('shrinks to fit a screen narrower than the max width', (
      tester,
    ) async {
      final rect = await _openMenuAt(
        tester,
        const Offset(2, 200),
        screen: const Size(310, 600),
        actions: _longAction,
      );

      expect(rect.left, greaterThanOrEqualTo(8));
      expect(rect.right, lessThanOrEqualTo(310 - 8));
    });
  });

  group('TwakeContextMenu vertical position', () {
    testWidgets('opens at the tap under a status bar', (tester) async {
      final rect = await _openMenuAt(
        tester,
        const Offset(40, 300),
        topInset: 47,
      );

      expect(rect.top, 300);
    });

    testWidgets('opens at the tap under a call band', (tester) async {
      final rect = await _openMenuAt(
        tester,
        const Offset(40, 300),
        topInset: 47,
        bandHeight: 80,
      );

      expect(rect.top, 300);
    });

    testWidgets('opens to the right of a tap under a call band', (
      tester,
    ) async {
      final rect = await _openMenuAt(
        tester,
        const Offset(40, 300),
        topInset: 47,
        bandHeight: 80,
      );

      expect(rect.left, 40);
    });

    testWidgets('opens to the left of a tap near the right edge under a call '
        'band', (tester) async {
      final rect = await _openMenuAt(
        tester,
        const Offset(350, 300),
        topInset: 47,
        bandHeight: 80,
      );

      expect(rect.right, 350);
    });

    testWidgets('keeps the whole card on screen near the bottom', (
      tester,
    ) async {
      final rect = await _openMenuAt(
        tester,
        const Offset(40, 830),
        topInset: 47,
      );

      expect(rect.bottom, lessThanOrEqualTo(_phone.height));
    });

    testWidgets('keeps the whole card above a bottom inset', (tester) async {
      final rect = await _openMenuAt(
        tester,
        const Offset(40, 830),
        topInset: 47,
        bottomInset: 34,
      );

      expect(rect.bottom, lessThanOrEqualTo(_phone.height - 34));
    });

    testWidgets('keeps the whole card on screen near the bottom under a '
        'call band', (tester) async {
      final rect = await _openMenuAt(
        tester,
        const Offset(40, 830),
        topInset: 47,
        bandHeight: 80,
      );

      expect(rect.bottom, lessThanOrEqualTo(_phone.height));
      expect(rect.top, greaterThanOrEqualTo(80));
    });
  });

  group('TwakeContextMenu entry animation', () {
    testWidgets('scales and fades the menu with transitions, not Opacity', (
      tester,
    ) async {
      await _openMenuAt(tester, const Offset(40, 200));

      final card = find.byType(Card);
      expect(
        find.ancestor(of: card, matching: find.byType(Opacity)),
        findsNothing,
      );
      expect(
        find.ancestor(of: card, matching: find.byType(ScaleTransition)),
        findsOneWidget,
      );
      final fade = tester.widget<FadeTransition>(
        find.ancestor(of: card, matching: find.byType(FadeTransition)).first,
      );
      expect(fade.opacity.value, 1.0);
    });
  });
}
