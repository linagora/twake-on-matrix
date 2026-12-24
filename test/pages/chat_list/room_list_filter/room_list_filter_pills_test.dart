import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:linagora_design_flutter/twake_ui/twake_ui_colors.dart';
import 'package:twake_chat/domain/spaces/folders.dart';
import 'package:twake_chat/domain/spaces/room_list_filter.dart';
import 'package:twake_chat/pages/chat_list/room_list_filter/room_list_filter_pills.dart';
import 'package:twake_chat/providers/room_list/folders_controller.dart';
import 'package:twake_chat/providers/room_list/room_list_filter_controller.dart';

import '../../../providers/fake_active_account.dart';
import '../../../utils/app_theme.dart';
import '../../../utils/pump_localized.dart';

late ProviderContainer _container;

Future<void> _pump(
  WidgetTester tester,
  List<Folder> folders, {
  bool enabled = true,
  double width = 400,
  Brightness brightness = Brightness.light,
}) async {
  tester.view.physicalSize = Size(width, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  _container = ProviderContainer.test(
    retry: (_, _) => null,
    overrides: [
      ...activeAccountOverrides(null),
      roomListFoldersProvider.overrideWithValue(folders),
    ],
  );
  await pumpLocalized(
    tester,
    _container,
    Scaffold(body: RoomListFilterPills(enabled: enabled)),
    theme: await appThemeOf(tester, brightness),
  );
}

Finder _pillFinder(String label) =>
    find.ancestor(of: find.text(label), matching: find.byType(Material)).first;

Material _pill(WidgetTester tester, String label) =>
    tester.widget<Material>(_pillFinder(label));

Color? _labelColor(WidgetTester tester, String label) =>
    tester.widget<Text>(find.text(label)).style?.color;

RoomListFilter _selected() => _container.read(roomListFilterControllerProvider);

const _spaces = Folder.builtin(BuiltinFolder.spaces);

void main() {
  testWidgets('always_showsAllThenTheFoldersOnOneRow', (tester) async {
    await _pump(tester, const [_spaces, Folder.user('Work', emoji: '💼')]);

    final all = tester.getRect(find.text('All'));
    final spaces = tester.getRect(find.text('Spaces'));
    final work = tester.getRect(find.text('💼 Work'));
    expect(spaces.left, greaterThan(all.right));
    expect(work.left, greaterThan(spaces.right));
    expect(spaces.center.dy, moreOrLessEquals(all.center.dy));
  });

  for (final (mode, brightness, tokens) in [
    ('light', Brightness.light, TwakeUiColors.light),
    ('dark', Brightness.dark, TwakeUiColors.dark),
  ]) {
    testWidgets('whenSelected_isFilledInPrimaryWithoutCheckMark_$mode', (
      tester,
    ) async {
      await _pump(tester, const [_spaces], brightness: brightness);

      expect(_pill(tester, 'All').color, tokens.primary.main);
      expect(_labelColor(tester, 'All'), tokens.primary.contrastText);
      expect(find.byIcon(Icons.check), findsNothing);
    });

    testWidgets('whenNotSelected_isGreyWithoutBorder_$mode', (tester) async {
      await _pump(tester, const [_spaces], brightness: brightness);

      final pill = _pill(tester, 'Spaces');
      expect(pill.color, tokens.background.defaultColor);
      expect(pill.shape, const StadiumBorder());
      expect(_labelColor(tester, 'Spaces'), tokens.text.primary);
    });
  }

  testWidgets('always_startsOnTheSixteenPointEdge', (tester) async {
    await _pump(tester, const [_spaces]);

    final first = find
        .ancestor(of: find.text('All'), matching: find.byType(Material))
        .first;
    expect(tester.getRect(first).left, 16);
  });

  testWidgets('whenFoldersOverflow_scrollsSidewaysWithoutArrows', (
    tester,
  ) async {
    await _pump(tester, [
      for (var i = 0; i < 8; i++) Folder.user('Folder $i'),
    ], width: 320);

    expect(tester.takeException(), isNull);
    expect(find.byIcon(Icons.chevron_right), findsNothing);
    await tester.drag(
      find.byWidgetPredicate(
        (w) => w is Scrollable && w.axis == Axis.horizontal,
      ),
      const Offset(-1000, 0),
    );
    await tester.pumpAndSettle();
    expect(tester.getRect(find.text('Folder 7')).right, lessThan(320));
  });

  testWidgets('whenPillIsTapped_selectsItsFolder', (tester) async {
    await _pump(tester, const [_spaces]);

    await tester.tap(find.text('Spaces'));
    await tester.pump();

    expect(_selected(), const RoomListFilter.builtin(BuiltinFolder.spaces));
    expect(_pill(tester, 'Spaces').color, TwakeUiColors.light.primary.main);
  });

  testWidgets('whenTappedJustBelowThePill_selectsItsFolder', (tester) async {
    await _pump(tester, const [_spaces]);
    final pill = tester.getRect(_pillFinder('Spaces'));

    await tester.tapAt(Offset(pill.center.dx, pill.bottom + 6));
    await tester.pump();

    expect(_selected(), const RoomListFilter.builtin(BuiltinFolder.spaces));
  });

  testWidgets('whenPillIsLongPressed_opensTheFolderMenu', (tester) async {
    await _pump(tester, const [_spaces]);

    await tester.longPress(find.text('Spaces'));
    await tester.pumpAndSettle();

    expect(find.text('Edit folder'), findsOneWidget);
  });

  testWidgets('whenDisabled_aTapChangesNothing', (tester) async {
    await _pump(tester, const [_spaces], enabled: false);

    await tester.tap(find.text('Spaces'));
    await tester.pump();

    expect(_selected(), const RoomListFilter.all());
  });
}
