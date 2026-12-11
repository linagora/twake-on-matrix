import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:twake_chat/widgets/twake_components/filter_pills.dart';

import 'activity_test_support.dart';

/// #3812: the filters and the search of the Activity look like the ones of
/// Chats (#3773).
void main() {
  group('filter pills', _filterPillTests);
  group('touch target', _touchTargetTests);
  group('page', _pageTests);
}

final _modes = [
  ('light', Brightness.light, TwakeUiColors.light),
  ('dark', Brightness.dark, TwakeUiColors.dark),
];

/// The page in the theme of the app, in [brightness].
Future<void> _pumpPage(
  WidgetTester tester, {
  Brightness brightness = Brightness.light,
}) => pumpActivityPage(
  tester,
  ActivityPageSetup(
    repository: FakeActivityRepository(),
    appTheme: true,
    brightness: brightness,
  ),
);

Material _pill(WidgetTester tester, String label) => tester.widget<Material>(
  find
      .descendant(
        of: find.widgetWithText(FilterPill, label),
        matching: find.byType(Material),
      )
      .first,
);

Color? _labelColor(WidgetTester tester, String label) =>
    tester.widget<Text>(find.text(label)).style?.color;

void _filterPillTests() {
  testWidgets('the filters are pills on one row, from the 16 pt edge', (
    tester,
  ) async {
    await _pumpPage(tester);

    expect(find.byType(FilterPill), findsNWidgets(4));
    expect(find.byType(ChoiceChip), findsNothing);
    expect(tester.getRect(find.byType(FilterPill).first).left, 16);
    final all = tester.getCenter(find.text('All')).dy;
    expect(tester.getCenter(find.text('Replies')).dy, moreOrLessEquals(all));
  });

  for (final (mode, brightness, tokens) in _modes) {
    testWidgets('in $mode mode, the selected filter is filled in primary, '
        'without check mark', (tester) async {
      await _pumpPage(tester, brightness: brightness);

      expect(_pill(tester, 'All').color, tokens.primary.main);
      expect(_labelColor(tester, 'All'), tokens.primary.contrastText);
      expect(find.byIcon(Icons.check), findsNothing);
    });

    testWidgets('in $mode mode, the other filters are grey, without border', (
      tester,
    ) async {
      await _pumpPage(tester, brightness: brightness);

      expect(_pill(tester, 'Unread').color, tokens.background.defaultColor);
      expect(_pill(tester, 'Unread').shape, const StadiumBorder());
      expect(_labelColor(tester, 'Unread'), tokens.text.primary);
    });
  }

  testWidgets('a tapped filter becomes the selected one', (tester) async {
    await _pumpPage(tester);

    await selectFilter(tester, 'Mentions');

    expect(_pill(tester, 'Mentions').color, TwakeUiColors.light.primary.main);
    final selected = tester
        .widgetList<FilterPill>(find.byType(FilterPill))
        .where((pill) => pill.isSelected);
    expect(selected.map((pill) => pill.label), ['Mentions']);
  });
}

void _touchTargetTests() {
  testWidgets('a tap just above the pill still selects it', (tester) async {
    await _pumpPage(tester);
    final pill = tester.getRect(
      find
          .descendant(
            of: find.widgetWithText(FilterPill, 'Unread'),
            matching: find.byType(Material),
          )
          .first,
    );

    await tester.tapAt(Offset(pill.center.dx, pill.top - 6));
    await tester.pump();

    expect(_pill(tester, 'Unread').color, TwakeUiColors.light.primary.main);
  });
}

void _pageTests() {
  testWidgets('the page is paper, so the grey pills and search stand out', (
    tester,
  ) async {
    await _pumpPage(tester);

    final scaffold = tester.widget<Scaffold>(find.byType(Scaffold).first);
    // No colour of its own: the page takes the paper of the theme.
    expect(scaffold.backgroundColor, isNull);
  });

  testWidgets('the search field is the shared search bar', (tester) async {
    await _pumpPage(tester);

    expect(find.byType(LinagoraSearchBar), findsOneWidget);
  });
}
