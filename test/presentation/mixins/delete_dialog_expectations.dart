import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:twake_chat/utils/dialog/twake_dialog.dart';

/// What a delete confirmation shows when a message reached the server.
const deleteConsequenceEn =
    "This can't be undone, and it applies to everyone in the chat.";

Finder _button(String label) => find.ancestor(
  of: find.text(label),
  matching: find.byWidgetPredicate((w) => w is ButtonStyleButton),
);

/// The Delete button of the open dialog is painted red with white text.
void expectDeleteButtonIsRed(WidgetTester tester, {String label = 'Delete'}) {
  final colors = LinagoraSysColors.material();
  final painted = tester.widget<Material>(
    find.descendant(of: _button(label), matching: find.byType(Material)).first,
  );
  expect(painted.color, colors.error, reason: 'Delete is not red');
  final text = tester.widget<Text>(
    find.descendant(of: _button(label), matching: find.text(label)),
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

/// The painted outline of the [label] button is a pill, whatever shape class
/// draws it: each corner follows a circle of half the button height.
void _expectPill(WidgetTester tester, String label) {
  final surface = find
      .descendant(of: _button(label), matching: find.byType(Material))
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
      reason: '$label is not a pill: a corner is too square ($shape)',
    );
    expect(
      outline.contains(centre + diagonal * (radius - 2)),
      isTrue,
      reason: '$label is not a pill: a corner is cut too deep ($shape)',
    );
  }
}

/// Every painted line of [text] is centred in the dialog: the box of a
/// start-aligned text can be centred while its lines are not.
void _expectLinesCentred(WidgetTester tester, String text) {
  final paragraph = tester.renderObject<RenderParagraph>(
    find.descendant(of: find.text(text), matching: find.byType(RichText)),
  );
  final lines = <double, Rect>{};
  for (var i = 0; i < text.length; i++) {
    if (text[i] == ' ') continue;
    final boxes = paragraph.getBoxesForSelection(
      TextSelection(baseOffset: i, extentOffset: i + 1),
    );
    for (final box in boxes) {
      final rect = box.toRect();
      lines[rect.top] = lines[rect.top]?.expandToInclude(rect) ?? rect;
    }
  }
  expect(lines, isNotEmpty);
  final dialogCentre = tester
      .getCenter(find.byKey(TwakeDialog.showConfirmAlertDialogKey))
      .dx;
  for (final line in lines.values) {
    expect(
      paragraph.localToGlobal(line.center).dx,
      moreOrLessEquals(dialogCentre, epsilon: 1),
      reason: 'a line of "$text" is not centred',
    );
  }
}

/// A confirmation for events that never reached the server: they only go from
/// this device, so nothing is said about the other members.
void testUnsentDeleteConfirmation(
  String name, {
  required String title,
  required Future<void> Function(WidgetTester tester) open,
}) {
  group('$name confirmation, nothing was sent', () {
    testWidgets('it does not say it applies to everyone', (tester) async {
      await open(tester);

      expect(find.text(title), findsOneWidget);
      expect(_button('Delete'), findsOneWidget);
      expect(_button('Cancel'), findsOneWidget);
      expect(find.text(deleteConsequenceEn), findsNothing);
    });

    testWidgets('Delete is close to the title', (tester) async {
      await open(tester);

      final gap =
          tester.getRect(_button('Delete')).top -
          tester.getRect(find.text(title)).bottom;
      expect(gap, greaterThan(0));
      expect(gap, lessThanOrEqualTo(24));
    });
  });
}

/// The layout and ways out shared by every delete confirmation. [open] shows
/// the dialog titled [title]; [deletedIds] is what was deleted since.
void testDeleteConfirmation(
  String name, {
  required String title,
  required Future<void> Function(WidgetTester tester) open,
  required List<String> Function() deletedIds,
}) {
  final dialog = find.byKey(TwakeDialog.showConfirmAlertDialogKey);

  void expectCancelled() {
    expect(find.text(title), findsNothing, reason: 'the dialog is still open');
    expect(deletedIds(), isEmpty);
  }

  group('$name confirmation', () {
    testWidgets('Cancel sits below Delete, both full width', (tester) async {
      await open(tester);

      expectCancelBelowDeleteFullWidth(tester);
    });

    // [open] uses the app's theme, whose text buttons are small rounded
    // rectangles by default.
    for (final label in ['Delete', 'Cancel']) {
      testWidgets('$label is a pill with the app theme', (tester) async {
        await open(tester);

        _expectPill(tester, label);
      });
    }

    testWidgets('the consequence is close to the title', (tester) async {
      await open(tester);

      final gap =
          tester.getRect(find.text(deleteConsequenceEn)).top -
          tester.getRect(find.text(title)).bottom;
      expect(gap, greaterThan(0));
      expect(gap, lessThanOrEqualTo(12));
    });

    testWidgets('Delete is close to the consequence', (tester) async {
      await open(tester);

      final gap =
          tester.getRect(_button('Delete')).top -
          tester.getRect(find.text(deleteConsequenceEn)).bottom;
      expect(gap, greaterThan(0));
      expect(gap, lessThanOrEqualTo(24));
    });

    testWidgets('the title is centred', (tester) async {
      await open(tester);

      _expectLinesCentred(tester, title);
    });

    testWidgets('the consequence is centred', (tester) async {
      await open(tester);

      _expectLinesCentred(tester, deleteConsequenceEn);
    });

    testWidgets('it is found by the confirm dialog key', (tester) async {
      await open(tester);

      expect(
        find.descendant(of: dialog, matching: find.text(title)),
        findsOneWidget,
      );
    });

    testWidgets('tapping outside deletes nothing', (tester) async {
      await open(tester);

      await tester.tapAt(const Offset(5, 5));
      await tester.pumpAndSettle();

      expectCancelled();
    });

    // Tests always run on a desktop host.
    testWidgets('on desktop, the close icon deletes nothing', (tester) async {
      await open(tester);

      await tester.tap(
        find.descendant(of: dialog, matching: find.byType(IconButton)),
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
      await open(tester);
      expect(tester.takeException(), isNull);

      await tester.ensureVisible(_button('Cancel'));
      await tester.pumpAndSettle();
      expect(_button('Cancel').hitTestable(), findsOneWidget);
      await tester.tap(_button('Cancel'));
      await tester.pumpAndSettle();

      expectCancelled();
    });
  });
}
