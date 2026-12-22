import 'dart:ui' show CheckedState;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/forward/forward_recent_chat_list.dart';
import 'package:twake_chat/pages/forward/recent_chat_list.dart';

import '../../utils/accessible_name.dart';

class _FakeClient extends Fake implements Client {
  @override
  String? get userID => '@me:example.com';

  @override
  List<String> get ignoredUsers => [];
}

class _FakeRoom extends Fake implements Room {
  _FakeRoom(this.id, this._name);

  @override
  final String id;

  final String _name;

  @override
  Client get client => _FakeClient();

  @override
  Uri? get avatar => null;

  @override
  String getLocalizedDisplayname([MatrixLocalizations? i18n]) => _name;

  @override
  bool get encrypted => false;

  @override
  bool get isFavourite => false;

  @override
  Map<String, Tag> get tags => {};

  @override
  PushRuleState get pushRuleState => PushRuleState.notify;

  @override
  Event? get lastEvent => null;

  @override
  StrippedStateEvent? getState(String type, [String stateKey = '']) => null;

  @override
  DateTime get latestEventReceivedTime => DateTime(2026, 12, 1);

  @override
  List<User> get typingUsers => [];
}

late ValueNotifier<List<String>> _selected;
late List<String> _taps;

SemanticsFinder get _checkables => focusableNodes(
  (node) =>
      node.getSemanticsData().flagsCollection.isChecked != CheckedState.none,
);

Future<void> _pump(WidgetTester tester) async {
  _selected = ValueNotifier(['!bob']);
  addTearDown(_selected.dispose);
  _taps = [];
  final scroll = ScrollController();
  addTearDown(scroll.dispose);
  await tester.pumpWidget(
    MaterialApp(
      theme: ThemeData(extensions: [LinagoraTextThemeExtension.material()]),
      locale: const Locale('en'),
      localizationsDelegates: L10n.localizationsDelegates,
      supportedLocales: L10n.supportedLocales,
      home: Scaffold(
        body: ForwardRecentChatList(
          rooms: [
            _FakeRoom('!alice', 'Alice Martin'),
            _FakeRoom('!bob', 'Bob'),
          ],
          recentChatScrollController: scroll,
          selectedChatNotifier: _selected,
          onSelectedChat: _taps.add,
        ),
      ),
    ),
  );
  await tester.pump();
}

Future<void> _pumpShareList(WidgetTester tester) async {
  final selected = ValueNotifier('!bob');
  addTearDown(selected.dispose);
  _taps = [];
  final scroll = ScrollController();
  addTearDown(scroll.dispose);
  await tester.pumpWidget(
    MaterialApp(
      theme: ThemeData(extensions: [LinagoraTextThemeExtension.material()]),
      locale: const Locale('en'),
      localizationsDelegates: L10n.localizationsDelegates,
      supportedLocales: L10n.supportedLocales,
      home: Scaffold(
        body: RecentChatList(
          rooms: [
            _FakeRoom('!alice', 'Alice Martin'),
            _FakeRoom('!bob', 'Bob'),
          ],
          recentChatScrollController: scroll,
          selectedChatNotifier: selected,
          onSelectedChat: _taps.add,
        ),
      ),
    ),
  );
  await tester.pump();
}

void main() {
  _sharingListTests();
  _forwardNodeTests();
  _forwardActionTests();
}

void _sharingListTests() {
  testWidgets('sharing: each chat is one radio node carrying its name and '
      'selected state', (tester) async {
    final handle = tester.ensureSemantics();
    await _pumpShareList(tester);

    final nodes = _checkables.evaluate().toList();
    expect(nodes, hasLength(2));
    expect(accessibleName(nodes[0]), contains('Alice Martin'));
    expect(accessibleName(nodes[1]), contains('Bob'));
    expect(nodes.map((n) => n.getSemanticsData().flagsCollection.isChecked), [
      CheckedState.isFalse,
      CheckedState.isTrue,
    ]);
    expect(byAccessibleName(RegExp('Alice Martin')), findsOneWidget);
    handle.dispose();
  });

  testWidgets('sharing: activating a chat node selects it once', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await _pumpShareList(tester);

    tester.semantics.tap(byAccessibleName(RegExp('Alice Martin')));
    await tester.pump();

    expect(_taps, ['!alice']);
    handle.dispose();
  });
}

void _forwardNodeTests() {
  testWidgets('each recipient is one checkable node', (tester) async {
    final handle = tester.ensureSemantics();
    await _pump(tester);

    expect(_checkables, findsExactly(2));
    handle.dispose();
  });

  testWidgets('the checkable node carries the room name', (tester) async {
    final handle = tester.ensureSemantics();
    await _pump(tester);

    final labels = _checkables.evaluate().map(accessibleName).toList();
    expect(labels[0], contains('Alice Martin'));
    expect(labels[1], contains('Bob'));
    handle.dispose();
  });

  testWidgets('the node says whether the recipient is selected', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await _pump(tester);

    final nodes = _checkables.evaluate().toList();
    expect(
      nodes[0].getSemanticsData().flagsCollection.isChecked,
      CheckedState.isFalse,
    );
    expect(
      nodes[1].getSemanticsData().flagsCollection.isChecked,
      CheckedState.isTrue,
    );

    _selected.value = ['!alice', '!bob'];
    await tester.pump();

    final after = _checkables.evaluate().toList();
    expect(
      after[0].getSemanticsData().flagsCollection.isChecked,
      CheckedState.isTrue,
    );
    handle.dispose();
  });
}

void _forwardActionTests() {
  testWidgets('the name belongs to the checkable node, not to a second node', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await _pump(tester);

    final named = byAccessibleName(RegExp('Alice Martin'));
    expect(named, findsOneWidget);
    expect(
      named.evaluate().single.getSemanticsData().flagsCollection.isChecked,
      isNot(CheckedState.none),
    );
    handle.dispose();
  });

  testWidgets('activating the recipient node toggles it once', (tester) async {
    final handle = tester.ensureSemantics();
    await _pump(tester);

    tester.semantics.tap(byAccessibleName(RegExp('Alice Martin')));
    await tester.pump();

    expect(_taps, ['!alice']);
    handle.dispose();
  });

  testWidgets('no tap target of the list is left without a name', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await _pump(tester);

    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    handle.dispose();
  });
}
