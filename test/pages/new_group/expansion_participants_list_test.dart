import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/new_group/widget/expansion_participants_list.dart';

List<SemanticsData> _allNodes(WidgetTester tester) {
  final found = <SemanticsData>[];
  void walk(SemanticsNode node) {
    if (!node.isMergedIntoParent) found.add(node.getSemanticsData());
    node.visitChildren((child) {
      walk(child);
      return true;
    });
  }

  walk(tester.binding.pipelineOwner.semanticsOwner!.rootSemanticsNode!);
  return found;
}

void main() {
  testWidgets('the participants header is one tappable node, with no disabled '
      'button', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      const MaterialApp(
        locale: Locale('en'),
        localizationsDelegates: L10n.localizationsDelegates,
        supportedLocales: L10n.supportedLocales,
        home: Scaffold(body: ExpansionParticipantsList(contactsList: {})),
      ),
    );
    await tester.pumpAndSettle();

    final nodes = _allNodes(tester);
    expect(nodes.where((n) => n.hasAction(SemanticsAction.tap)), hasLength(1));
    expect(
      nodes.where(
        (n) =>
            n.hasFlag(SemanticsFlag.hasEnabledState) &&
            !n.hasFlag(SemanticsFlag.isEnabled),
      ),
      isEmpty,
    );
    handle.dispose();
  });

  testWidgets('a tap on the chevron toggles the list', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        localizationsDelegates: L10n.localizationsDelegates,
        supportedLocales: L10n.supportedLocales,
        home: Scaffold(body: ExpansionParticipantsList(contactsList: {})),
      ),
    );

    await tester.tap(find.byIcon(Icons.expand_less));
    await tester.pump();

    expect(find.byIcon(Icons.expand_more), findsOneWidget);
  });
}
