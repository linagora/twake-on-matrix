import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';

/// What every delete confirmation shows, in English.
const deleteConsequenceEn =
    "This can't be undone, and it applies to everyone in the chat.";

/// What every delete confirmation shows, in French.
const deleteConsequenceFr = 'Action définitive, pour tous les membres.';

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

/// Cancel above Delete, both as wide as each other (full width).
void expectDeleteBelowCancelFullWidth(
  WidgetTester tester, {
  String delete = 'Delete',
  String cancel = 'Cancel',
}) {
  final deleteRect = tester.getRect(_button(delete));
  final cancelRect = tester.getRect(_button(cancel));
  expect(
    deleteRect.top,
    greaterThanOrEqualTo(cancelRect.bottom),
    reason: 'Delete is not below Cancel',
  );
  expect(deleteRect.left, moreOrLessEquals(cancelRect.left, epsilon: 0.5));
  expect(deleteRect.width, moreOrLessEquals(cancelRect.width, epsilon: 0.5));
  final dialog = tester.getRect(
    find.ancestor(of: _button(delete), matching: find.byType(Column)).first,
  );
  expect(
    deleteRect.width,
    moreOrLessEquals(dialog.width, epsilon: 0.5),
    reason: 'Delete is not full width',
  );
}
