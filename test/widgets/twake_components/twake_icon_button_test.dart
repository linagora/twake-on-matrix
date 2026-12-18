import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/widgets/twake_components/twake_icon_button.dart';

// Expected API after the fix (A01): `onTapDown` keeps its signature but is
// fired on activation (tap up, semantic tap, Enter, Space), never on pointer
// down. Its TapDownDetails.globalPosition is the pointer position for a
// pointer tap and the centre of the button's render box otherwise.

const _more = 'More';
const _svg = 'assets/images/audio_speed_1x.svg';

Future<List<TapDownDetails>> _pumpMenuButton(
  WidgetTester tester, {
  bool svg = false,
  bool enabled = true,
  double size = 20,
  double imageSize = 16,
  TwakeTapTargetSize tapTargetSize = TwakeTapTargetSize.padded,
}) async {
  final calls = <TapDownDetails>[];
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: Align(
          alignment: Alignment.topLeft,
          child: Padding(
            padding: const EdgeInsets.all(100),
            child: TwakeIconButton(
              icon: svg ? null : Icons.more_vert,
              imagePath: svg ? _svg : null,
              imageSize: svg ? imageSize : null,
              size: size,
              paddingAll: 0,
              tapTargetSize: tapTargetSize,
              tooltip: _more,
              onTapDown: enabled ? calls.add : null,
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return calls;
}

const _box = 48.0;

/// Unit direction of each edge of the 48 dp box, from its centre.
const _edges = <String, Offset>{
  'left': Offset(-1, 0),
  'right': Offset(1, 0),
  'top': Offset(0, -1),
  'bottom': Offset(0, 1),
};

/// The middle of an edge of the centred 48 dp box, moved [outward] px away
/// from the centre (negative = inside).
Offset _boxPoint(WidgetTester tester, Offset direction, double outward) =>
    tester.getCenter(find.byType(TwakeIconButton)) +
    direction * (_box / 2 + outward);

SemanticsNode _theButton(WidgetTester tester) {
  final buttons = _buttons(tester);
  expect(buttons, hasLength(1), reason: 'exactly one button node expected');
  return buttons.single;
}

List<SemanticsNode> _buttons(WidgetTester tester) {
  final found = <SemanticsNode>[];
  void walk(SemanticsNode node) {
    if (node.hasFlag(SemanticsFlag.isButton)) found.add(node);
    node.visitChildren((c) {
      walk(c);
      return true;
    });
  }

  walk(tester.binding.pipelineOwner.semanticsOwner!.rootSemanticsNode!);
  return found;
}

void main() {
  group('menu button activation (A01)', () {
    testWidgets('a semantic tap opens the menu exactly once, anchored on the '
        'button', (tester) async {
      final handle = tester.ensureSemantics();
      final calls = await _pumpMenuButton(tester);

      final node = _theButton(tester);
      tester.binding.pipelineOwner.semanticsOwner!.performAction(
        node.id,
        SemanticsAction.tap,
      );
      await tester.pump();

      expect(calls, hasLength(1));
      expect(
        tester
            .getRect(find.byType(TwakeIconButton))
            .contains(calls.single.globalPosition),
        isTrue,
      );
      handle.dispose();
    });

    testWidgets('Enter on the focused button opens the menu exactly once', (
      tester,
    ) async {
      final calls = await _pumpMenuButton(tester);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();

      expect(calls, hasLength(1));
      expect(
        tester
            .getRect(find.byType(TwakeIconButton))
            .contains(calls.single.globalPosition),
        isTrue,
      );
    });

    testWidgets('Space on the focused button opens the menu exactly once', (
      tester,
    ) async {
      final calls = await _pumpMenuButton(tester);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pump();

      expect(calls, hasLength(1));
    });

    testWidgets('a normal tap opens the menu exactly once at the finger', (
      tester,
    ) async {
      final calls = await _pumpMenuButton(tester);
      final at =
          tester.getCenter(find.byType(TwakeIconButton)) + const Offset(3, 2);
      await tester.tapAt(at);
      await tester.pump();

      expect(calls, hasLength(1));
      expect(calls.single.globalPosition, at);
    });

    testWidgets('pressing down does not open the menu before release', (
      tester,
    ) async {
      final calls = await _pumpMenuButton(tester);
      final gesture = await tester.startGesture(
        tester.getCenter(find.byType(TwakeIconButton)),
      );
      await tester.pump(const Duration(milliseconds: 100));
      expect(calls, isEmpty);
      await gesture.up();
    });

    testWidgets('pressing then dragging away cancels: the menu never opens', (
      tester,
    ) async {
      final calls = await _pumpMenuButton(tester);
      final gesture = await tester.startGesture(
        tester.getCenter(find.byType(TwakeIconButton)),
      );
      await tester.pump(const Duration(milliseconds: 200));
      await gesture.moveBy(const Offset(300, 0));
      await gesture.up();
      await tester.pump();

      expect(calls, isEmpty);
    });
  });

  group('button semantics and target (A08)', () {
    for (final svg in [false, true]) {
      final variant = svg ? 'SVG' : 'icon';

      testWidgets('$variant variant: one enabled button node with a tap '
          'action', (tester) async {
        final handle = tester.ensureSemantics();
        await _pumpMenuButton(tester, svg: svg);

        final node = _theButton(tester);
        final data = node.getSemanticsData();
        expect(node.hasFlag(SemanticsFlag.hasEnabledState), isTrue);
        expect(node.hasFlag(SemanticsFlag.isEnabled), isTrue);
        expect(data.hasAction(SemanticsAction.tap), isTrue);
        expect(data.label, contains(_more));
        handle.dispose();
      });

      testWidgets('$variant variant without a callback is a disabled button', (
        tester,
      ) async {
        final handle = tester.ensureSemantics();
        await _pumpMenuButton(tester, svg: svg, enabled: false);

        final node = _theButton(tester);
        expect(node.hasFlag(SemanticsFlag.hasEnabledState), isTrue);
        expect(node.hasFlag(SemanticsFlag.isEnabled), isFalse);
        handle.dispose();
      });

      testWidgets('$variant variant takes at least 48x48 of layout with a '
          '24 dp icon and no padding', (tester) async {
        await _pumpMenuButton(tester, svg: svg, size: 24);

        final size = tester.getSize(find.byType(TwakeIconButton));
        expect(size.width, greaterThanOrEqualTo(48));
        expect(size.height, greaterThanOrEqualTo(48));
      });

      testWidgets('$variant variant with shrinkWrap keeps the size of its '
          '14 dp icon', (tester) async {
        await _pumpMenuButton(
          tester,
          svg: svg,
          size: 14,
          imageSize: 14,
          tapTargetSize: TwakeTapTargetSize.shrinkWrap,
        );

        final icon = find.descendant(
          of: find.byType(TwakeIconButton),
          matching: find.byType(svg ? SvgPicture : Icon),
        );
        final size = tester.getSize(find.byType(TwakeIconButton));
        expect(size, tester.getSize(icon));
        expect(size.height, 14);
      });

      testWidgets('$variant variant meets the tap target guidelines', (
        tester,
      ) async {
        final handle = tester.ensureSemantics();
        await _pumpMenuButton(tester, svg: svg);

        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
        handle.dispose();
      });

      for (final edge in _edges.entries) {
        testWidgets('$variant variant: a tap 2 px inside the ${edge.key} '
            'edge of its 48 dp box taps once', (tester) async {
          final calls = await _pumpMenuButton(tester, svg: svg);

          await tester.tapAt(_boxPoint(tester, edge.value, -2));
          await tester.pump();

          expect(calls, hasLength(1));
        });

        testWidgets('$variant variant: a tap 2 px outside the ${edge.key} '
            'edge of its 48 dp box does nothing', (tester) async {
          final calls = await _pumpMenuButton(tester, svg: svg);

          await tester.tapAt(_boxPoint(tester, edge.value, 2));
          await tester.pump();

          expect(calls, isEmpty);
        });
      }
    }
  });
}
