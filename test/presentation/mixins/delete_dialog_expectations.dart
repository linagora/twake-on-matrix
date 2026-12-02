import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:twake_chat/utils/dialog/twake_dialog.dart';

/// What a delete confirmation shows when a message reached the server.
const deleteConsequenceEn =
    "This can't be undone, and it applies to everyone in the chat.";

Finder get _dialog => find.byKey(TwakeDialog.showConfirmAlertDialogKey);

Finder get _consequence => find.text(deleteConsequenceEn);

Finder _button(String label) => find.ancestor(
  of: find.text(label),
  matching: find.byWidgetPredicate((w) => w is ButtonStyleButton),
);

/// The Delete button of the open dialog is painted red with white text.
void expectDeleteButtonIsRed(WidgetTester tester) {
  final colors = LinagoraSysColors.material();
  final button = _button('Delete');
  final painted = tester.widget<Material>(
    find.descendant(of: button, matching: find.byType(Material)).first,
  );
  expect(painted.color, colors.error, reason: 'Delete is not red');
  final text = tester.widget<Text>(
    find.descendant(of: button, matching: find.text('Delete')),
  );
  expect(text.style?.color, colors.onError, reason: 'Delete text not white');
}

/// Delete above Cancel, both as wide as each other (full width).
void expectCancelBelowDeleteFullWidth(WidgetTester tester) {
  final deleteRect = tester.getRect(_button('Delete'));
  final cancelRect = tester.getRect(_button('Cancel'));
  expect(
    cancelRect.top,
    greaterThanOrEqualTo(deleteRect.bottom),
    reason: 'Cancel is not below Delete',
  );
  expect(cancelRect.left, moreOrLessEquals(deleteRect.left, epsilon: 0.5));
  expect(cancelRect.width, moreOrLessEquals(deleteRect.width, epsilon: 0.5));
  final surface = tester.getRect(
    find.ancestor(of: _button('Delete'), matching: find.byType(Material)).first,
  );
  expect(
    deleteRect.left - surface.left,
    inInclusiveRange(0, 32),
    reason: 'Delete is not full width (left margin)',
  );
  expect(
    surface.right - deleteRect.right,
    inInclusiveRange(0, 32),
    reason: 'Delete is not full width (right margin)',
  );
}

/// The painted outline of [button] is a pill, whatever shape class draws it:
/// each corner follows a circle of half the button height.
void _expectPill(WidgetTester tester, Finder button) {
  final surface = find
      .descendant(of: button, matching: find.byType(Material))
      .first;
  final shape = tester.widget<Material>(surface).shape;
  final rect = Offset.zero & tester.getSize(surface);
  final outline = shape!.getOuterPath(rect, textDirection: TextDirection.ltr);
  final radius = rect.height / 2;
  for (final (dx, dy) in const [(-1, -1), (1, -1), (-1, 1), (1, 1)]) {
    final centre = Offset(
      dx < 0 ? rect.left + radius : rect.right - radius,
      rect.center.dy,
    );
    final diagonal = Offset.fromDirection(Offset(1.0 * dx, 1.0 * dy).direction);
    expect(
      outline.contains(centre + diagonal * (radius + 2)),
      isFalse,
      reason: 'not a pill: a corner is too square ($shape)',
    );
    expect(
      outline.contains(centre + diagonal * (radius - 2)),
      isTrue,
      reason: 'not a pill: a corner is cut too deep ($shape)',
    );
  }
}

/// The rectangle of each painted line, spaces left out.
Iterable<Rect> _paintedLines(RenderParagraph paragraph) {
  final text = paragraph.text.toPlainText();
  final boxes = [
    for (var i = 0; i < text.length; i++)
      if (text[i] != ' ')
        ...paragraph.getBoxesForSelection(
          TextSelection(baseOffset: i, extentOffset: i + 1),
        ),
  ];
  final lines = <double, Rect>{};
  for (final box in boxes) {
    final rect = box.toRect();
    lines[rect.top] = lines[rect.top]?.expandToInclude(rect) ?? rect;
  }
  return lines.values;
}

/// Every painted line of [text] is centred in the dialog: the box of a
/// start-aligned text can be centred while its lines are not.
void _expectLinesCentred(WidgetTester tester, Finder text) {
  final paragraph = tester.renderObject<RenderParagraph>(
    find.descendant(of: text, matching: find.byType(RichText)),
  );
  final lines = _paintedLines(paragraph);
  expect(lines, isNotEmpty);
  final dialogCentre = tester.getCenter(_dialog).dx;
  for (final line in lines) {
    expect(
      paragraph.localToGlobal(line.center).dx,
      moreOrLessEquals(dialogCentre, epsilon: 1),
      reason: 'a line of "${paragraph.text.toPlainText()}" is not centred',
    );
  }
}

/// [below] starts under [above], at most [max] pixels lower.
void _expectCloseBelow(
  WidgetTester tester, {
  required Finder above,
  required Finder below,
  required double max,
}) {
  final gap = tester.getRect(below).top - tester.getRect(above).bottom;
  expect(gap, greaterThan(0));
  expect(gap, lessThanOrEqualTo(max));
}

/// A delete confirmation under test: [open] shows the dialog titled [title].
class DeleteConfirmation {
  const DeleteConfirmation({
    required this.name,
    required this.title,
    required this.open,
  });

  final String name;
  final String title;
  final Future<void> Function(WidgetTester tester) open;

  Finder get titleText => find.text(title);
}

/// A confirmation for events that never reached the server: they only go from
/// this device, so nothing is said about the other members.
void testUnsentDeleteConfirmation(DeleteConfirmation confirmation) {
  group('${confirmation.name} confirmation, nothing was sent', () {
    testWidgets('it does not say it applies to everyone', (tester) async {
      await confirmation.open(tester);

      expect(confirmation.titleText, findsOneWidget);
      expect(_button('Delete'), findsOneWidget);
      expect(_button('Cancel'), findsOneWidget);
      expect(_consequence, findsNothing);
    });

    testWidgets('Delete is close to the title', (tester) async {
      await confirmation.open(tester);

      _expectCloseBelow(
        tester,
        above: confirmation.titleText,
        below: _button('Delete'),
        max: 24,
      );
    });
  });
}

/// The layout and ways out shared by every delete confirmation. [deletedIds]
/// is what was deleted since the dialog opened.
void testDeleteConfirmation(
  DeleteConfirmation confirmation, {
  required List<String> Function() deletedIds,
}) {
  group('${confirmation.name} confirmation', () {
    _testButtons(confirmation);
    _testTexts(confirmation);
    _testDismissal(confirmation, () {
      expect(
        confirmation.titleText,
        findsNothing,
        reason: 'the dialog is still open',
      );
      expect(deletedIds(), isEmpty);
    });
  });
}

void _testButtons(DeleteConfirmation confirmation) {
  testWidgets('Cancel sits below Delete, both full width', (tester) async {
    await confirmation.open(tester);

    expectCancelBelowDeleteFullWidth(tester);
  });

  // The dialog opens with the app's theme, whose text buttons are small
  // rounded rectangles by default.
  for (final label in ['Delete', 'Cancel']) {
    testWidgets('$label is a pill with the app theme', (tester) async {
      await confirmation.open(tester);

      _expectPill(tester, _button(label));
    });
  }
}

void _testTexts(DeleteConfirmation confirmation) {
  final title = confirmation.titleText;

  for (final (name, above, below, max) in [
    ('the consequence is close to the title', title, _consequence, 12.0),
    (
      'Delete is close to the consequence',
      _consequence,
      _button('Delete'),
      24.0,
    ),
  ]) {
    testWidgets(name, (tester) async {
      await confirmation.open(tester);

      _expectCloseBelow(tester, above: above, below: below, max: max);
    });
  }

  for (final (name, text) in [
    ('the title is centred', title),
    ('the consequence is centred', _consequence),
  ]) {
    testWidgets(name, (tester) async {
      await confirmation.open(tester);

      _expectLinesCentred(tester, text);
    });
  }

  testWidgets('it is found by the confirm dialog key', (tester) async {
    await confirmation.open(tester);

    expect(find.descendant(of: _dialog, matching: title), findsOneWidget);
  });
}

/// Each way out closes the dialog and deletes nothing ([expectCancelled]).
void _testDismissal(
  DeleteConfirmation confirmation,
  VoidCallback expectCancelled,
) {
  testWidgets('tapping outside deletes nothing', (tester) async {
    await confirmation.open(tester);

    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();

    expectCancelled();
  });

  // Tests always run on a desktop host.
  testWidgets('on desktop, the close icon deletes nothing', (tester) async {
    await confirmation.open(tester);

    await tester.tap(
      find.descendant(of: _dialog, matching: find.byType(IconButton)),
    );
    await tester.pumpAndSettle();

    expectCancelled();
  });

  testWidgets('with very large text on a small phone, nothing overflows and '
      'Cancel can be reached', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 568);
    tester.platformDispatcher.textScaleFactorTestValue = 3;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await confirmation.open(tester);
    expect(tester.takeException(), isNull);

    await tester.ensureVisible(_button('Cancel'));
    await tester.pumpAndSettle();
    expect(_button('Cancel').hitTestable(), findsOneWidget);
    await tester.tap(_button('Cancel'));
    await tester.pumpAndSettle();

    expectCancelled();
  });
}
