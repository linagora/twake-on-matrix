import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:linagora_design_flutter/twake_ui/twake_ui_colors.dart';
import 'package:twake_chat/domain/spaces/folders.dart';
import 'package:twake_chat/domain/spaces/room_list_filter.dart';
import 'package:twake_chat/pages/chat_list/room_list_filter/room_list_filter_bar.dart';
import 'package:twake_chat/providers/room_list/folders_controller.dart';
import 'package:twake_chat/providers/room_list/room_list_filter_controller.dart';
import 'package:twake_chat/widgets/twake_components/filter_pills.dart';

import '../../../utils/app_theme.dart';
import '../../../utils/pump_localized.dart';
import '../../../providers/fake_active_account.dart';

void main() {
  _roomListFilterBarTests();
  _roomListFilterBarOverflowTests();
  _roomListFilterBarScrollTests();
}

late ProviderContainer _container;

Future<void> _pump(
  WidgetTester tester,
  List<Folder> folders, {
  bool enabled = true,
  double textScale = 1,
  Brightness brightness = Brightness.light,
}) async {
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
    MediaQuery(
      data: MediaQueryData(textScaler: TextScaler.linear(textScale)),
      child: Scaffold(body: RoomListFilterBar(enabled: enabled)),
    ),
    theme: await appThemeOf(tester, brightness),
  );
}

// A hidden arrow keeps its place: only a visible one takes a tap.
Finder _arrow(String tooltip) => find.byTooltip(tooltip).hitTestable();

FinderBase<SemanticsNode> _arrowSemantics(String tooltip) =>
    find.semantics.byPredicate((node) => node.tooltip == tooltip);

RoomListFilter _selected() => _container.read(roomListFilterControllerProvider);

void _roomListFilterBarTests() {
  group('RoomListFilterBar', () {
    testWidgets('always_showsAllThenTheFoldersByName', (tester) async {
      await _pump(tester, const [
        Folder.builtin(BuiltinFolder.spaces),
        Folder.builtin(BuiltinFolder.unread, name: 'New'),
        Folder.user('Work', emoji: '💼'),
      ]);

      final labels = tester
          .widgetList<Text>(find.byType(Text))
          .map((text) => text.data)
          .toList();
      expect(labels, ['All', 'Spaces', 'New', '💼 Work']);
    });

    testWidgets('whenChipIsTapped_selectsItsViewAndShowsItsMenu', (
      tester,
    ) async {
      await _pump(tester, const [Folder.builtin(BuiltinFolder.spaces)]);
      expect(find.byIcon(Icons.more_vert), findsNothing);

      await tester.tap(find.text('Spaces'));
      await tester.pump();

      expect(_selected(), const RoomListFilter.builtin(BuiltinFolder.spaces));
      expect(find.byIcon(Icons.more_vert), findsOneWidget);
    });

    testWidgets('whenAllIsSelected_hasNoMenu', (tester) async {
      await _pump(tester, const []);

      await tester.tap(find.text('All'));
      await tester.pump();

      expect(_selected(), const RoomListFilter.all());
      expect(find.byIcon(Icons.more_vert), findsNothing);
    });

    testWidgets('whenMenuIsOpened_offersToEditAndDelete', (tester) async {
      await _pump(tester, const [Folder.user('Work')]);
      await tester.tap(find.text('Work'));
      await tester.pump();

      await tester.tap(find.byIcon(Icons.more_vert));
      await tester.pumpAndSettle();

      expect(find.text('Edit folder'), findsOneWidget);
      expect(find.text('Delete folder'), findsOneWidget);
    });

    testWidgets('whenNothingOverflows_hasNoArrow', (tester) async {
      await _pump(tester, const [Folder.user('Work')]);
      await tester.pump();

      expect(find.byTooltip('Previous'), findsNothing);
      expect(find.byTooltip('Next'), findsNothing);
    });
  });
}

void _roomListFilterBarOverflowTests() {
  group('RoomListFilterBar', () {
    testWidgets('whenTheRowOverflows_showsOnlyTheNextArrowAtTheStart', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final semantics = tester.ensureSemantics();
      await _pump(tester, [
        for (var i = 0; i < 8; i++) Folder.user('Folder number $i'),
      ]);
      await tester.pump();
      await tester.pump();

      expect(_arrow('Previous'), findsNothing);
      expect(_arrow('Next'), findsOneWidget);
      expect(_arrowSemantics('Previous'), findsNothing);
      expect(_arrowSemantics('Next'), findsOneWidget);
      semantics.dispose();
    });

    testWidgets('whenScrolled_showsOnlyTheArrowsThatCanStillScroll', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await _pump(tester, [
        for (var i = 0; i < 8; i++) Folder.user('Folder number $i'),
      ]);
      await tester.pump();
      await tester.pump();
      final chipsLeft = tester.getTopLeft(
        find.byKey(const ValueKey('room_list_filter_chips')),
      );

      await tester.tap(_arrow('Next'));
      await tester.pumpAndSettle();

      expect(_arrow('Previous'), findsOneWidget);
      expect(_arrow('Next'), findsOneWidget);
      expect(
        tester.getTopLeft(find.byKey(const ValueKey('room_list_filter_chips'))),
        chipsLeft,
      );

      final position = tester
          .state<ScrollableState>(find.byType(Scrollable))
          .position;
      // The lazy list finds its true end while it lays the chips out.
      while (position.pixels < position.maxScrollExtent) {
        position.jumpTo(position.maxScrollExtent);
        await tester.pumpAndSettle();
      }

      expect(_arrow('Previous'), findsOneWidget);
      expect(_arrow('Next'), findsNothing);

      position.jumpTo(0);
      await tester.pumpAndSettle();

      expect(_arrow('Previous'), findsNothing);
      expect(_arrow('Next'), findsOneWidget);
    });

    testWidgets('whenScrolledAndBackInOneFrame_keepsPreviousHidden', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await _pump(tester, [
        for (var i = 0; i < 8; i++) Folder.user('Folder number $i'),
      ]);
      await tester.pump();
      await tester.pump();
      final position = tester
          .state<ScrollableState>(find.byType(Scrollable))
          .position;

      position.jumpTo(20);
      position.jumpTo(0);
      await tester.pumpAndSettle();

      expect(_arrow('Previous'), findsNothing);
      expect(_arrow('Next'), findsOneWidget);
    });

    testWidgets('whenNameIsVeryLong_capsTheChipWidth', (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await _pump(tester, [Folder.user('W' * 60)]);

      final chip = find.byType(FilterPill);
      expect(tester.getSize(chip.last).width, lessThanOrEqualTo(240));
    });
  });
}

void _roomListFilterBarScrollTests() {
  group('RoomListFilterBar', () {
    testWidgets('whenTheSelectedChipEndsOffScreen_scrollsItIntoView', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final longName = 'L' * 60;
      await _pump(tester, [const Folder.user('A'), Folder.user(longName)]);
      await tester.pump();

      // The chip starts in view and its menu button is far out of it.
      await tester.tapAt(
        tester.getTopLeft(find.byType(FilterPill).last) + const Offset(20, 10),
      );
      await tester.pumpAndSettle();

      expect(
        tester.getRect(find.byIcon(Icons.more_vert)).right,
        lessThanOrEqualTo(360),
      );
    });

    for (final (mode, brightness, tokens) in [
      ('light', Brightness.light, TwakeUiColors.light),
      ('dark', Brightness.dark, TwakeUiColors.dark),
    ]) {
      testWidgets('always_showsThePillsOfThePhone_$mode', (tester) async {
        await _pump(tester, const [
          Folder.user('Work'),
        ], brightness: brightness);
        Material pill(String label) => tester.widget<Material>(
          find
              .descendant(
                of: find.widgetWithText(FilterPill, label),
                matching: find.byType(Material),
              )
              .first,
        );

        expect(find.byType(FilterChip), findsNothing);
        expect(pill('All').color, tokens.primary.main);
        expect(pill('Work').color, tokens.background.defaultColor);
        expect(pill('Work').shape, const StadiumBorder());
      });
    }

    testWidgets('whenTextIsVeryLarge_capsItLikeThePhone', (tester) async {
      await _pump(tester, const [Folder.user('Work')], textScale: 2);

      expect(
        MediaQuery.textScalerOf(tester.element(find.text('Work'))).scale(10),
        moreOrLessEquals(13),
      );
    });

    testWidgets('whenDisabled_ignoresATap', (tester) async {
      await _pump(tester, const [Folder.user('Work')], enabled: false);

      await tester.tap(find.text('Work'));
      await tester.pump();

      expect(_selected(), const RoomListFilter.all());
    });

    testWidgets('whenRightClicked_opensTheMenuAtThePointer', (tester) async {
      await _pump(tester, const [Folder.user('Work')]);

      await tester.tapAt(
        tester.getCenter(find.text('Work')),
        buttons: kSecondaryButton,
      );
      await tester.pumpAndSettle();

      expect(find.text('Edit folder'), findsOneWidget);
    });
  });
}
