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

late List<String> _taps;

SemanticsFinder get _checkables => focusableNodes(
  (node) =>
      node.getSemanticsData().flagsCollection.isChecked != CheckedState.none,
);

List<CheckedState> _checkedStates() => [
  for (final node in _checkables.evaluate())
    node.getSemanticsData().flagsCollection.isChecked,
];

typedef _List = ({
  String kind,
  (Widget, VoidCallback) Function(List<Room>, ScrollController) build,
  List<CheckedState> afterSelectingAlice,
});

final List<_List> _lists = [
  (
    kind: 'forwarding',
    build: (rooms, scroll) {
      final selected = ValueNotifier(['!bob']);
      addTearDown(selected.dispose);
      return (
        ForwardRecentChatList(
          rooms: rooms,
          recentChatScrollController: scroll,
          selectedChatNotifier: selected,
          onSelectedChat: _taps.add,
        ),
        () => selected.value = ['!alice', '!bob'],
      );
    },
    afterSelectingAlice: [CheckedState.isTrue, CheckedState.isTrue],
  ),
  (
    kind: 'sharing',
    build: (rooms, scroll) {
      final selected = ValueNotifier('!bob');
      addTearDown(selected.dispose);
      return (
        RecentChatList(
          rooms: rooms,
          recentChatScrollController: scroll,
          selectedChatNotifier: selected,
          onSelectedChat: _taps.add,
        ),
        () => selected.value = '!alice',
      );
    },
    afterSelectingAlice: [CheckedState.isTrue, CheckedState.isFalse],
  ),
];

Future<VoidCallback> _pump(WidgetTester tester, _List list) async {
  _taps = [];
  final scroll = ScrollController();
  addTearDown(scroll.dispose);
  final (widget, selectAlice) = list.build([
    _FakeRoom('!alice', 'Alice Martin'),
    _FakeRoom('!bob', 'Bob'),
  ], scroll);
  await tester.pumpWidget(
    MaterialApp(
      theme: ThemeData(extensions: [LinagoraTextThemeExtension.material()]),
      locale: const Locale('en'),
      localizationsDelegates: L10n.localizationsDelegates,
      supportedLocales: L10n.supportedLocales,
      home: Scaffold(body: widget),
    ),
  );
  await tester.pump();
  return selectAlice;
}

void main() {
  for (final list in _lists) {
    _nodeTests(list);
    _actionTests(list);
  }
}

void _nodeTests(_List list) {
  testWidgets('${list.kind}: each chat is one checkable node carrying its '
      'name', (tester) async {
    final handle = tester.ensureSemantics();
    await _pump(tester, list);

    expect(_checkables, findsExactly(2));
    final names = _checkables.evaluate().map(accessibleName).toList();
    expect(names[0], contains('Alice Martin'));
    expect(names[1], contains('Bob'));
    handle.dispose();
  });

  testWidgets('${list.kind}: the node says whether the chat is selected', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    final selectAlice = await _pump(tester, list);

    expect(_checkedStates(), [CheckedState.isFalse, CheckedState.isTrue]);

    selectAlice();
    await tester.pump();

    expect(_checkedStates(), list.afterSelectingAlice);
    handle.dispose();
  });
}

void _actionTests(_List list) {
  testWidgets('${list.kind}: the name belongs to the checkable node, not to a '
      'second node', (tester) async {
    final handle = tester.ensureSemantics();
    await _pump(tester, list);

    final named = byAccessibleName(RegExp('Alice Martin'));
    expect(named, findsOneWidget);
    expect(
      named.evaluate().single.getSemanticsData().flagsCollection.isChecked,
      isNot(CheckedState.none),
    );
    handle.dispose();
  });

  testWidgets('${list.kind}: activating a chat node selects it once', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await _pump(tester, list);

    tester.semantics.tap(byAccessibleName(RegExp('Alice Martin')));
    await tester.pump();

    expect(_taps, ['!alice']);
    handle.dispose();
  });

  testWidgets('${list.kind}: no tap target of the list is left without a '
      'name', (tester) async {
    final handle = tester.ensureSemantics();
    await _pump(tester, list);

    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    handle.dispose();
  });
}
