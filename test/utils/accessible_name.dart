import 'dart:ui' show Tristate;

import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';

String accessibleName(SemanticsNode node) {
  final data = node.getSemanticsData();
  return [data.label, data.tooltip].where((s) => s.isNotEmpty).join(', ');
}

SemanticsFinder focusableNodes(bool Function(SemanticsNode node) test) => find
    .semantics
    .byPredicate((node) => !node.isMergedIntoParent && test(node));

SemanticsFinder byAccessibleName(Pattern name) => focusableNodes((node) {
  final actual = accessibleName(node);
  return name is String ? actual == name : name.allMatches(actual).isNotEmpty;
});

bool isActivatableButton(SemanticsNode node) {
  final data = node.getSemanticsData();
  return data.flagsCollection.isButton &&
      data.hasAction(SemanticsAction.tap) &&
      data.flagsCollection.isEnabled != Tristate.isFalse;
}
