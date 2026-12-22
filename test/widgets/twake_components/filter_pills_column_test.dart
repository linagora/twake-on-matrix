import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/domain/spaces/folders.dart';
import 'package:twake_chat/pages/chat_list/room_list_filter/room_list_filter_bar.dart';
import 'package:twake_chat/providers/room_list/folders_controller.dart';
import 'package:twake_chat/widgets/twake_components/filter_pills.dart';

import '../../providers/fake_active_account.dart';
import '../../utils/app_font.dart';
import '../../utils/pump_localized.dart';
import '../../utils/rendered_text.dart';

const _longName = 'Quarterly planning and budget review for the whole company';
const _phone = (window: 360.0, column: 360.0);
const _desktop = (window: 1200.0, column: 472.0);

enum _Bar {
  shared,
  chatList;

  Widget get widget => switch (this) {
    shared => FilterPills(
      semanticsLabel: 'Filters',
      pills: [FilterPill(label: _longName, isSelected: false, onTap: () {})],
    ),
    chatList => const RoomListFilterBar(),
  };
}

Future<void> _pump(
  WidgetTester tester,
  _Bar bar, {
  required double scale,
  ({double window, double column}) frame = _desktop,
}) async {
  tester.view.physicalSize = Size(frame.window, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  final container = ProviderContainer.test(
    retry: (_, _) => null,
    overrides: [
      ...activeAccountOverrides(null),
      roomListFoldersProvider.overrideWithValue(const [Folder.user(_longName)]),
    ],
  );
  await pumpLocalized(
    tester,
    container,
    Scaffold(
      body: Align(
        alignment: Alignment.topLeft,
        child: SizedBox(width: frame.column, child: bar.widget),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Finder get _row => find.byType(Scrollable).first;

Finder get _longPill =>
    find.ancestor(of: find.text(_longName), matching: find.byType(FilterPill));

Future<void> _showLongPill(WidgetTester tester) async {
  await tester.scrollUntilVisible(find.text(_longName), 100, scrollable: _row);
  await tester.ensureVisible(_longPill);
  await tester.pumpAndSettle();
}

void _widthTests(_Bar bar) {
  for (final frame in [_phone, _desktop]) {
    testWidgets('a long ${bar.name} pill fits the visible row of a '
        '${frame.column} dp column at text scale 3', (tester) async {
      await _pump(tester, bar, scale: 3, frame: frame);

      await _showLongPill(tester);

      final row = tester.getRect(_row);
      final pill = tester.getRect(_longPill);
      expect(pill.width, lessThanOrEqualTo(row.width + 0.5));
      expect(pill.left, greaterThanOrEqualTo(row.left - 0.5));
      expect(pill.right, lessThanOrEqualTo(row.right + 0.5));
      expect(
        tester.paragraph(find.text(_longName)).overflow,
        TextOverflow.ellipsis,
      );
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('a long ${bar.name} pill keeps its 240 dp cap at text scale 1', (
    tester,
  ) async {
    await _pump(tester, bar, scale: 1);

    await _showLongPill(tester);

    final shape = find.descendant(
      of: _longPill,
      matching: find.byType(Material),
    );
    expect(tester.getSize(shape.first).width, 240);
  });
}

void _heightTests(_Bar bar) {
  testWidgets('the ${bar.name} pills keep a 48 dp target at the small in-app '
      'text size', (tester) async {
    await _pump(tester, bar, scale: 0.9);

    final target = find.descendant(
      of: find.byType(FilterPill).first,
      matching: find.byType(GestureDetector),
    );
    expect(tester.getSize(target.first).height, greaterThanOrEqualTo(48));
    expect(tester.getSize(_row).height, greaterThanOrEqualTo(48));
  });

  testWidgets('the ${bar.name} row still grows with a larger text', (
    tester,
  ) async {
    await _pump(tester, bar, scale: 2);

    expect(tester.getSize(_row).height, greaterThan(48));
  });
}

void main() {
  setUpAll(loadAppFont);

  for (final bar in _Bar.values) {
    _widthTests(bar);
    _heightTests(bar);
  }
}
