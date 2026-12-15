import 'dart:ui' show Tristate;

import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';

/// What a screen reader announces for a control: its label, and its tooltip
/// when it has one. Reads the merged data, because a button's flags and its
/// tooltip often sit on two nodes that the framework merges into one.
String accessibleName(SemanticsNode node) {
  final data = node.getSemanticsData();
  return [data.label, data.tooltip].where((s) => s.isNotEmpty).join(', ');
}

/// Nodes a screen reader can land on: the ones merged into a parent are read
/// as part of it, not on their own.
SemanticsFinder focusableNodes(bool Function(SemanticsNode node) test) => find
    .semantics
    .byPredicate((node) => !node.isMergedIntoParent && test(node));

SemanticsFinder byAccessibleName(Pattern name) => focusableNodes((node) {
  final actual = accessibleName(node);
  return name is String ? actual == name : name.allMatches(actual).isNotEmpty;
});

/// A control that can be activated: a button with a tap action, enabled.
bool isActivatableButton(SemanticsNode node) {
  final data = node.getSemanticsData();
  return data.flagsCollection.isButton &&
      data.hasAction(SemanticsAction.tap) &&
      data.flagsCollection.isEnabled != Tristate.isFalse;
}
