import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/chat_list/room_list_filter/add_to_space_row.dart';

import '../../../utils/app_theme.dart';
import '../../../utils/pump_localized.dart';

final l10n = lookupL10n(const Locale('en'));
final label = l10n.spaceAddRoom;

Future<void> pumpRow(
  WidgetTester tester, {
  VoidCallback? onAddRoom,
  VoidCallback? onAddSubspace,
  Brightness brightness = Brightness.light,
}) async => pumpLocalized(
  tester,
  ProviderContainer.test(retry: (_, _) => null),
  theme: await appThemeOf(tester, brightness),
  Scaffold(
    body: AddToSpaceRow(
      depth: 1,
      onAddRoom: onAddRoom ?? () {},
      onAddSubspace: onAddSubspace ?? () {},
    ),
  ),
);

/// An entry of the open menu, by what it says.
Finder entry(String text) => find.widgetWithText(MenuItemButton, text);

Future<void> openMenu(WidgetTester tester) async {
  await tester.tap(find.text(label));
  await tester.pumpAndSettle();
}

void main() {
  group('AddToSpaceRow', () {
    _appearance();
    _menuContent();
    _menuChoices();
  });
}

void _appearance() {
  for (final (mode, brightness, tokens) in [
    ('light', Brightness.light, TwakeUiColors.light),
    ('dark', Brightness.dark, TwakeUiColors.dark),
  ]) {
    testWidgets('names what it adds, in the $mode primary colour', (
      tester,
    ) async {
      await pumpRow(tester, brightness: brightness);

      final text = tester.widget<Text>(find.text(label));
      final style = DefaultTextStyle.of(
        tester.element(find.text(label)),
      ).style.merge(text.style);
      expect(style.color, tokens.primary.main);
    });
  }

  testWidgets('shows a « + » where the avatars are', (tester) async {
    await pumpRow(tester);

    expect(find.byIcon(Icons.add), findsOneWidget);
    expect(
      tester.getCenter(find.byIcon(Icons.add)).dx,
      lessThan(tester.getTopLeft(find.text(label)).dx),
    );
  });
}

void _menuContent() {
  testWidgets('shows no menu before a tap', (tester) async {
    await pumpRow(tester);

    expect(entry(l10n.newGroupChat), findsNothing);
    expect(entry(l10n.newSpace), findsNothing);
  });

  testWidgets('a tap on the line opens a menu: a new group chat or a new '
      'space', (tester) async {
    await pumpRow(tester);

    await openMenu(tester);

    expect(entry(l10n.newGroupChat), findsOneWidget);
    expect(entry(l10n.newSpace), findsOneWidget);
    expect(
      find.descendant(
        of: entry(l10n.newGroupChat),
        matching: find.byIcon(Icons.group),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: entry(l10n.newSpace),
        matching: find.byIcon(Icons.view_in_ar),
      ),
      findsOneWidget,
    );
  });
}

void _menuChoices() {
  testWidgets('« New Group Chat » adds a room, not a sub-space', (
    tester,
  ) async {
    var rooms = 0;
    var subspaces = 0;
    await pumpRow(
      tester,
      onAddRoom: () => rooms++,
      onAddSubspace: () => subspaces++,
    );

    await openMenu(tester);
    await tester.tap(entry(l10n.newGroupChat));
    await tester.pumpAndSettle();

    expect(rooms, 1);
    expect(subspaces, 0);
    expect(entry(l10n.newGroupChat), findsNothing);
  });

  testWidgets('« New space » adds a sub-space, not a room', (tester) async {
    var rooms = 0;
    var subspaces = 0;
    await pumpRow(
      tester,
      onAddRoom: () => rooms++,
      onAddSubspace: () => subspaces++,
    );

    await openMenu(tester);
    await tester.tap(entry(l10n.newSpace));
    await tester.pumpAndSettle();

    expect(subspaces, 1);
    expect(rooms, 0);
    expect(entry(l10n.newSpace), findsNothing);
  });

  testWidgets('a tap outside closes the menu and adds nothing', (tester) async {
    var added = 0;
    await pumpRow(
      tester,
      onAddRoom: () => added++,
      onAddSubspace: () => added++,
    );

    await openMenu(tester);
    await tester.tapAt(const Offset(5, 590));
    await tester.pumpAndSettle();

    expect(entry(l10n.newGroupChat), findsNothing);
    expect(entry(l10n.newSpace), findsNothing);
    expect(added, 0);
  });
}
